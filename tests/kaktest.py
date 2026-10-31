"""A small driver for testing Kakoune with real keys.

Starts a Kakoune server (kak -d) and a client with the JSON UI connected to
it (kak -c -ui json). Keys go to the stdin of the client as JSON-RPC -- the
same path as the keys a user presses (hooks, on-key, prompt, NormalIdle
included). State is read with `kak -p`; everything drawn on the screen (face
colors, status line, info, menu) comes from the `draw*` messages.

Known traps (all found by measuring):
  - Every key must be its own element: ["2", "g"]; a single "2g" is ignored.
  - ensure_ascii=False is required: Kakoune does not decode "\\u0131" escapes.
  - In Kakoune 2026 the user-mode key is <space>.
"""

import itertools
import json
import os
import shutil
import subprocess
import tempfile
import threading
import time

PLUGIN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_ids = itertools.count(1)


def plugin_sources():
    """Commands that source every .kak file of the plugin."""
    files = sorted(f for f in os.listdir(PLUGIN) if f.endswith(".kak"))
    return "; ".join("source '%s'" % os.path.join(PLUGIN, f) for f in files)


class Kak:
    def __init__(self, cwd, edit=None, full_config=False, init="", rows=40, cols=120):
        """full_config=False: the plugin only (-n), the result does not
        depend on the kakrc of the user. True: all settings of the user (to
        measure the interplay with plugins like giallo)."""
        self.cwd = cwd
        # A session name per instance: leftover helpers (giallo, kak-lsp) of
        # a killed session must not write into the next test of the same name.
        self.session = "orgtest%d_%d" % (os.getpid(), next(_ids))
        self.tmp = tempfile.mkdtemp(prefix="kaktest")
        self.ui = None
        daemon = ["kak", "-d", "-s", self.session] + ([] if full_config else ["-n"])
        self.daemon = subprocess.Popen(daemon, cwd=cwd, stdout=subprocess.DEVNULL,
                                       stderr=subprocess.DEVNULL)
        try:
            self._start(edit, init, full_config, rows, cols)
        except BaseException:
            self.close()
            raise

    def _start(self, edit, init, full_config, rows, cols):
        self._wait_session()
        if not full_config:
            # "kak -d -e ..." does not run the commands (no client); the
            # plugin is loaded into the server with kak -p.
            subprocess.run(["kak", "-p", self.session], input=(plugin_sources() + "\n").encode(),
                           timeout=10, check=True)
        client = ["kak", "-c", self.session, "-ui", "json"]
        # init first: like the kakrc, the settings are in place before files open.
        cmds = []
        if init:
            cmds.append(init)
        if edit:
            cmds.append("edit '%s'" % edit)
        if cmds:
            client += ["-e", "; ".join(cmds)]
        self.ui = subprocess.Popen(client, cwd=self.cwd, stdin=subprocess.PIPE,
                                   stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        self.screen = None      # the last draw: lines (each a list of atoms)
        self.status = ""        # text of the status line
        self.info = None        # text of the open info box (None if none)
        self.menu = None        # items of the open menu (None if none)
        self._lock = threading.Lock()
        threading.Thread(target=self._read, daemon=True).start()
        self._send("resize", [rows, cols])
        self.wait(lambda: self.screen is not None, what="first draw")

    # --- internals ----------------------------------------------------
    def _wait_session(self, timeout=10):
        end = time.time() + timeout
        while time.time() < end:
            out = subprocess.run(["kak", "-l"], capture_output=True, text=True).stdout
            if self.session in out.split():
                return
            time.sleep(0.05)
        raise RuntimeError("the kak session did not start")

    def _send(self, method, params):
        msg = json.dumps({"jsonrpc": "2.0", "method": method, "params": params},
                         ensure_ascii=False)
        self.ui.stdin.write((msg + "\n").encode())
        self.ui.stdin.flush()

    def _read(self):
        for line in self.ui.stdout:
            try:
                m = json.loads(line)
            except ValueError:
                continue
            meth, p = m.get("method"), m.get("params")
            with self._lock:
                if meth == "draw":
                    self.screen = p[0]
                elif meth == "draw_status":
                    self.status = "".join(a["contents"] for a in p[1])
                elif meth == "info_show":
                    self.info = "\n".join("".join(a["contents"] for a in ln) for ln in p[1])
                elif meth == "info_hide":
                    self.info = None
                elif meth == "menu_show":
                    self.menu = ["".join(a["contents"] for a in it) for it in p[0]]
                elif meth == "menu_hide":
                    self.menu = None

    # --- public -------------------------------------------------------
    def keys(self, *keys, wait=0.15):
        """Every argument is a key ("<ret>", "<space>", "x"...) or plain
        text ("abc" -> a, b, c). The keys go like real user input."""
        for k in keys:
            ks = [k] if (k.startswith("<") and k.endswith(">")) or len(k) == 1 else list(k)
            ks = ["<space>" if c == " " else c for c in ks]
            self._send("keys", ks)
        time.sleep(wait)

    def type(self, text, wait=0.15):
        """Sends text as if typed in insert mode (spaces and newlines included)."""
        ks = [{" ": "<space>", "\n": "<ret>", "<": "<lt>", ">": "<gt>"}.get(c, c) for c in text]
        self._send("keys", ks)
        time.sleep(wait)

    def run(self, command):
        """Runs a Kakoune command in the context of client0 (kak -p)."""
        subprocess.run(["kak", "-p", self.session],
                       input=("evaluate-commands -client client0 %%{ %s }\n" % command).encode(),
                       timeout=10, check=True)

    def query(self, expansion, timeout=5):
        """Returns the value of an expansion, e.g. "%val{bufname}"."""
        f = os.path.join(self.tmp, "q%f" % time.time())
        self.run("echo -to-file '%s' -- %s" % (f, expansion))
        end = time.time() + timeout
        while time.time() < end:
            if os.path.exists(f):
                time.sleep(0.02)
                with open(f, encoding="utf-8") as fh:
                    return fh.read()
            time.sleep(0.02)
        raise RuntimeError("no answer: " + expansion)

    def buffer_text(self):
        f = os.path.join(self.tmp, "b%f" % time.time())
        self.run("evaluate-commands -draft %%{ execute-keys '%%'; echo -to-file '%s' -- %%val{selection} }" % f)
        self.wait(lambda: os.path.exists(f), what="buffer text")
        time.sleep(0.02)
        with open(f, encoding="utf-8") as fh:
            return fh.read()

    def bufname(self):
        return self.query("%val{bufname}")

    def cursor_line(self):
        return int(self.query("%val{cursor_line}"))

    def screen_line(self, n):
        """Screen line n (from 0): [(text, foreground color), ...]."""
        with self._lock:
            return [(a["contents"], a["face"]["fg"]) for a in self.screen[n]]

    def debug_log(self):
        f = os.path.join(self.tmp, "d%f" % time.time())
        self.run("evaluate-commands -buffer *debug* %%{ evaluate-commands -draft %%{ execute-keys '%%'; echo -to-file '%s' -- %%val{selection} } }" % f)
        self.wait(lambda: os.path.exists(f), what="debug")
        time.sleep(0.02)
        with open(f, encoding="utf-8") as fh:
            return fh.read()

    def wait(self, pred, timeout=8, what="condition"):
        end = time.time() + timeout
        while time.time() < end:
            try:
                if pred():
                    return
            except Exception:
                pass
            time.sleep(0.05)
        raise TimeoutError("did not happen: " + what)

    def close(self):
        if self.ui:
            self.ui.kill()
        try:
            subprocess.run(["kak", "-p", self.session], input=b"kill!\n", timeout=5)
            self.daemon.wait(timeout=5)
        except Exception:
            # A stuck session: KakEnd does not run, so its helpers stay too.
            self.daemon.kill()
            self.daemon.wait()
            subprocess.run(["kak", "-clear"], timeout=5)
        self._kill_strays()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def _kill_strays(self):
        """Stops the processes left over from this session that run in the
        test directory (kak-lsp, celorga-lsp, giallo-kak). The directory comes
        from mkdtemp: it cannot be the working directory of another process."""
        for pid in filter(str.isdigit, os.listdir("/proc")):
            try:
                if os.readlink("/proc/%s/cwd" % pid) == self.cwd:
                    os.kill(int(pid), 15)
            except OSError:
                pass

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.close()
