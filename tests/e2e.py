#!/usr/bin/env python3
"""End-to-end tests: real keys, a clean Kakoune (kak -n) + this plugin only.

Run:  python3 tests/e2e.py            (all)
      python3 tests/e2e.py agenda     (those with "agenda" in the name)
      CELORGA_E2E_FULL=1 python3 tests/e2e.py
                                      (with all settings of the user: giallo, kak-lsp)
Needs the celorga CLI. giallo is absent by default: the plugin must work without it.
Tests run in English (celorga_lang en); a test sets fn.lang = "tr" for Turkish.
"""

import datetime
import os
import shutil
import sys
import tempfile
import time
import traceback

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kaktest import Kak  # noqa: E402

TESTS = []
FULL = os.environ.get("CELORGA_E2E_FULL") == "1"


def test(fn):
    TESTS.append(fn)
    return fn


class Env:
    """An empty org directory per test + a Kakoune looking at it."""

    def __init__(self, files, edit=None, lang="en"):
        self.dir = tempfile.mkdtemp(prefix="orge2e")
        for name, text in files.items():
            path = os.path.join(self.dir, name)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
        init = "set-option global celorga_directory '%s'; set-option global celorga_lang %s" % (self.dir, lang)
        try:
            self.k = Kak(self.dir, edit=edit, init=init, full_config=FULL)
        except BaseException:
            shutil.rmtree(self.dir, ignore_errors=True)
            raise

    def read(self, name):
        with open(os.path.join(self.dir, name), encoding="utf-8") as f:
            return f.read()

    def exists(self, name):
        return os.path.exists(os.path.join(self.dir, name))

    def wait_file(self, name, pred, what):
        self.k.wait(lambda: pred(self.read(name)), what=what)

    def close(self):
        self.k.close()
        shutil.rmtree(self.dir, ignore_errors=True)


def today(fmt="%Y-%m-%d %a"):
    return datetime.date.today().strftime(fmt)


def day(n=0):
    return (datetime.date.today() + datetime.timedelta(days=n)).strftime("%Y-%m-%d %a")


def eq(expected, got, what):
    if expected != got:
        raise AssertionError("%s\n  expected: %r\n  got:      %r" % (what, expected, got))


def contains(part, text, what):
    if part not in text:
        raise AssertionError("%s\n  wanted: %r\n  text:   %r" % (what, part, text))


# --- in an org file ----------------------------------------------------------

@test
def ret_cycles_checkbox_and_cookie(o):
    o.k.keys("2", "g", "<ret>")
    o.wait_file("a.org", lambda t: "[-] one" in t, "checkbox cycled")
    eq("* TODO A [0/2]\n- [-] one\n- [ ] two\n", o.read("a.org"), "file")
    o.k.wait(lambda: o.k.buffer_text() == o.read("a.org"), what="buffer reloaded")
    eq(2, o.k.cursor_line(), "cursor on the same line")
ret_cycles_checkbox_and_cookie.files = {"a.org": "* TODO A [/]\n- [ ] one\n- [ ] two\n"}


@test
def ret_brackets_on_heading_are_no_checkbox(o):
    # A "*" in column 0 is a heading, not a list item: it must not go to
    # celorga as a checkbox.
    o.k.keys("1", "g", "<ret>", wait=1.5)
    eq("* [ ] heading\n", o.read("a.org"), "file unchanged")
    log = o.k.debug_log()
    if "not a list checkbox" in log:
        raise AssertionError("sent to celorga as a checkbox: " + log[-300:])
ret_brackets_on_heading_are_no_checkbox.files = {"a.org": "* [ ] heading\n"}


@test
def ret_done_with_note(o):
    o.k.keys("1", "g", "<ret>")
    o.k.wait(lambda: o.k.bufname() == "*celorga-note*", what="note screen")
    o.k.type("finished")
    o.k.keys("<a-ret>")
    o.wait_file("a.org", lambda t: "  finished" in t, "note written")
    t = o.read("a.org")
    # one planning line, CLOSED inactive and last (the format of the Grove
    # phone app); celorga wrote it active on its own line, and Grove then did
    # not take the LOGBOOK for a drawer
    contains("* DONE Report\nSCHEDULED: <%s> CLOSED: [%s " % (today(), today()), t, "DONE + CLOSED")
    contains("]\n:LOGBOOK:\n- CLOSING NOTE <", t, "LOGBOOK right below the planning")
    o.k.wait(lambda: o.k.bufname() == "a.org", what="back in the file")
    eq(1, o.k.cursor_line(), "cursor on the heading")
ret_done_with_note.files = {"a.org": "* TODO Report\nSCHEDULED: <%s>\nbody\n" % today()}  # DONE in one press


@test
def cancel_done_task_keeps_dates(o):
    # On DONE -> CANCELED celorga turned the line "CLOSED: [..] SCHEDULED: <..>
    # DEADLINE: <..>" into a bare "CLOSED: <..>" (docs/celorga-issues.md: C5); the result is the Grove format
    o.k.keys("1", "g", "<space>", "m", "t", "k", wait=0.3)        # no note screen for CANCELED
    o.wait_file("a.org", lambda t: t.startswith("* CANCELED A") and "CLOSED: [" in t, "cancelled")
    t = o.read("a.org")
    contains("* CANCELED A\nSCHEDULED: <2026-10-11 Sun> DEADLINE: <2026-10-12 Mon> CLOSED: [", t, "dates kept")
    contains("]\nbody\n", t, "body")
cancel_done_task_keeps_dates.files = {
    "a.org": "* DONE A\nCLOSED: [2026-10-10 Sat 10:00] SCHEDULED: <2026-10-11 Sun> DEADLINE: <2026-10-12 Mon>\nbody\n"}


@test
def ret_moves_event_date(o):
    # A heading without a keyword (an event in Grove): <ret> only moves the
    # repeating date on; heading and LOGBOOK stay. Without a repeater only a message.
    o.k.keys("1", "g", "<ret>")
    o.wait_file("a.org", lambda t: day(7) in t, "event moved on")
    eq("* Take out the trash\nSCHEDULED: <%s 19:00 +1w>\n* Meeting\n<%s 10:00>\n" % (day(7), today()),
       o.read("a.org"), "only the date")
    o.k.wait(lambda: o.k.buffer_text() == o.read("a.org"), what="buffer reloaded")
    contains("event moved on", o.k.status, "message")
    o.k.keys("3", "g", "<ret>", wait=0.8)
    eq("* Take out the trash\nSCHEDULED: <%s 19:00 +1w>\n* Meeting\n<%s 10:00>\n" % (day(7), today()),
       o.read("a.org"), "an event without a repeater stays")
    contains("repeating date", o.k.status, "message")
    no_hook_errors(o)
ret_moves_event_date.files = {"a.org": "* Take out the trash\nSCHEDULED: <%s 19:00 +1w>\n* Meeting\n<%s 10:00>\n" % (today(), today())}


@test
def ret_reopens_done_task_keeps_date(o):
    # Doom: <ret> on a finished task makes it TODO again, no note screen. On the
    # Emacs line "CLOSED: [..] SCHEDULED: <..>" celorga dropped the date too
    # (docs/celorga-issues.md: C5; celorga-fix-planning.sh closed).
    o.k.keys("1", "g", "<ret>")
    o.wait_file("a.org", lambda t: t.startswith("* TODO Report"), "reopened")
    eq("* TODO Report\nSCHEDULED: <2026-10-11 Sun>\nbody\n", o.read("a.org"), "date kept, CLOSED gone")
    time.sleep(0.5)
    eq("a.org", o.k.bufname(), "no note screen")
    eq(1, o.k.cursor_line(), "cursor on the heading")
ret_reopens_done_task_keeps_date.files = {
    "a.org": "* DONE Report\nCLOSED: [2026-10-10 Sat 10:00] SCHEDULED: <2026-10-11 Sun>\nbody\n"}


@test
def todo_menu_fast_note_from_body(o):
    # The user types right after the menu without waiting: the note screen
    # must open in insert mode, no first letters lost.
    o.k._send("keys", ["2", "g", "<space>", "m", "t", "d", "P", "a", "r", "c", "e", "l", "<a-ret>"])
    o.wait_file("a.org", lambda t: "LOGBOOK" in t, "note written")
    contains("* DONE A\n", o.read("a.org"), "DONE")
    contains("  Parcel\n", o.read("a.org"), "the whole note")
todo_menu_fast_note_from_body.files = {"a.org": "* TODO A\nbody\n"}


@test
def note_cancel(o):
    o.k.keys("1", "g", "<ret>")
    o.k.wait(lambda: o.k.bufname() == "*celorga-note*", what="note screen")
    o.k.keys("<esc>", ":", "db!", "<ret>")
    o.k.wait(lambda: o.k.bufname() == "a.org", what="file after cancelling")
    t = o.read("a.org")
    contains("* DONE A\n", t, "DONE")
    if "LOGBOOK" in t:
        raise AssertionError("the cancelled note was written")
note_cancel.files = {"a.org": "* IN_PROGRESS A\n"}


@test
def no_errors_in_plain_kakoune(o):
    # Without kak-lsp and giallo, opening an org file must not write errors to *debug*.
    if FULL:
        return      # the full setup has errors of giallo itself
    o.k.keys("j", wait=0.8)
    log = o.k.debug_log()
    if "error" in log.lower():
        raise AssertionError(log[-400:])
no_errors_in_plain_kakoune.files = {"a.org": "* A\ntext\n"}


@test
def checkbox_check_uncheck(o):
    o.k.keys("2", "g", "<space>", "m", "x")
    o.wait_file("a.org", lambda t: "[X] a" in t, "checked")
    eq("* A [1/1]\n- [X] a\n", o.read("a.org"), "checked + cookie")
    o.k.keys("<space>", "m", "x")
    o.wait_file("a.org", lambda t: "[ ] a" in t, "unchecked")
checkbox_check_uncheck.files = {"a.org": "* A [/]\n- [ ] a\n"}


@test
def date_schedule(o):
    o.k.keys("2", "g", "<space>", "m", "d", "s", wait=0.5)
    o.k.type("+3")
    o.k.keys("<ret>")
    o.wait_file("a.org", lambda t: "SCHEDULED" in t, "scheduled")
    eq("* TODO A\nSCHEDULED: <%s>\nbody\n" % day(3), o.read("a.org"), "file")
date_schedule.files = {"a.org": "* TODO A\nbody\n"}


@test
def ret_advances_repeating_task(o):
    # Like Emacs: a repeating task, once done, is TODO again with the date one
    # repeat on, a state line in the LOGBOOK and LAST_REPEAT; no note screen
    # (Emacs org-log-repeat 'time).
    o.k.keys("1", "g", "<ret>")
    o.wait_file("a.org", lambda t: day(1) in t, "date moved on")
    t = o.read("a.org")
    contains("* TODO Workout\nSCHEDULED: <%s 07:30 +1d>\n:PROPERTIES:\n:LAST_REPEAT: [%s " % (day(1), day()), t, "new date")
    contains(':END:\n:LOGBOOK:\n- State "DONE"       from "TODO"       [%s ' % day(), t, "LOGBOOK")
    if "CLOSED" in t:
        raise AssertionError("CLOSED stayed:\n" + t)
    time.sleep(0.5)
    eq("a.org", o.k.bufname(), "no note screen")
    o.k.wait(lambda: o.k.buffer_text() == t, what="buffer reloaded")
ret_advances_repeating_task.files = {"a.org": "* TODO Workout\nSCHEDULED: <%s 07:30 +1d>\n" % today()}


@test
def reschedule_keeps_repeater_and_time(o):
    # celorga plan set dropped the time, the repeater and the warning (docs/celorga-issues.md: C7)
    o.k.keys("1", "g", "<space>", "m", "d", "s", wait=0.5)
    o.k.type("+3")
    o.k.keys("<ret>")
    # celorga first writes the bare date, the extras come back right after: wait for the end state
    try:
        o.wait_file("a.org", lambda t: "<%s 07:30 +1d -1d>" % day(3) in t, "rescheduled, extras kept")
    except TimeoutError:
        eq("* TODO Workout\nSCHEDULED: <%s 07:30 +1d -1d>\n" % day(3), o.read("a.org"), "extras kept")
    eq("* TODO Workout\nSCHEDULED: <%s 07:30 +1d -1d>\n" % day(3), o.read("a.org"), "file")
reschedule_keeps_repeater_and_time.files = {"a.org": "* TODO Workout\nSCHEDULED: <%s 07:30 +1d -1d>\n" % today()}


@test
def date_remove_repeater(o):
    # <space> m d r: celorga plan cancel-repeaters; date, time and warning stay
    o.k.keys("1", "g", "<space>", "m", "d", "r", wait=0.3)
    o.wait_file("a.org", lambda t: "+1d" not in t, "repeater removed")
    eq("* TODO Workout\nSCHEDULED: <%s 07:30 -1d>\n* TODO Once\nSCHEDULED: <%s>\n" % (today(), today()),
       o.read("a.org"), "only the repeater went")
    o.k.wait(lambda: "one-off" in o.k.status, what="message")
    o.k.keys("3", "g", "<space>", "m", "d", "r", wait=0.8)
    contains("no repeater", o.k.status, "message without a repeater")
    no_hook_errors(o)
date_remove_repeater.files = {"a.org": "* TODO Workout\nSCHEDULED: <%s 07:30 +1d -1d>\n* TODO Once\nSCHEDULED: <%s>\n" % (today(), today())}


@test
def date_spaceless_planning_not_doubled(o):
    o.k.keys("1", "g", "<space>", "m", "d", "s", wait=0.5)
    o.k.type("2026-12-01")
    o.k.keys("<ret>")
    o.wait_file("a.org", lambda t: "2026-12-01" in t, "scheduled")
    eq("* TODO A\nSCHEDULED: <2026-12-01 Tue>\n", o.read("a.org"), "one SCHEDULED")
date_spaceless_planning_not_doubled.files = {"a.org": "* TODO A\nSCHEDULED:<2026-09-24 Thu>\n"}


@test
def structure_move_and_undo(o):
    o.k.keys("2", "g", "<space>", "m", "s", "j", wait=0.8)
    eq("* A\n** A2\n** A1\n", o.k.buffer_text(), "moved")
    eq(3, o.k.cursor_line(), "the cursor went with the heading")
    o.k.keys("u", wait=0.5)
    eq("* A\n** A1\n** A2\n", o.k.buffer_text(), "back with one u")
    eq("* A\n** A1\n** A2\n", o.read("a.org"), "not written to disk")
structure_move_and_undo.files = {"a.org": "* A\n** A1\n** A2\n"}


@test
def ctrl_enter_new_item(o):
    o.k.keys("2", "g", "<c-ret>", wait=0.5)
    o.k.type("new")
    o.k.keys("<esc>", wait=0.3)
    eq("* X\n- [ ] one\n- [ ] new\n", o.k.buffer_text(), "new checkbox item")
ctrl_enter_new_item.files = {"a.org": "* X\n- [ ] one\n"}


@test
def outline_goto(o):
    o.k.keys("<space>", "m", ".", wait=0.5)
    o.k.wait(lambda: o.k.bufname() == "*celorga-outline*", what="outline opened")
    eq("* A\n** B\n* C\n", o.k.buffer_text(), "outline")
    o.k.keys("3", "g", "<ret>")
    o.k.wait(lambda: o.k.bufname() == "a.org", what="back to the file")
    eq(5, o.k.cursor_line(), "on heading C")
outline_goto.files = {"a.org": "* A\ntext\n** B\ntext\n* C\n"}


@test
def refile_within_file(o):
    o.k.keys("2", "g", "<space>", "m", "r", "r", wait=1.5)
    o.k.type("Target")
    o.k.keys("<tab>", wait=0.3)
    o.k.keys("<ret>")
    o.wait_file("a.org", lambda t: "** TODO X" in t, "moved")
    t = o.read("a.org")
    if t.index("* Target") > t.index("** TODO X"):
        raise AssertionError("wrong place: " + t)
refile_within_file.files = {"a.org": "* TODO X\nbody\n* Target\n"}


@test
def capture_task(o):
    # A fast user: menu and text at once.
    o.k._send("keys", ["<space>", "c", "t", "P", "a", "r", "c", "e", "l", "<a-ret>"])
    o.k.wait(lambda: o.exists("inbox.org"), what="inbox created")
    # CAPTURED inactive: an active stamp would be an event in the Emacs and Grove agendas
    o.wait_file("inbox.org", lambda t: "CAPTURED: [" in t, "entry with an inactive stamp")
    contains("* TODO Parcel\nCAPTURED: [", o.read("inbox.org"), "entry")
    o.k.wait(lambda: o.k.bufname() == "a.org", what="back")
capture_task.files = {"a.org": "* A\n"}


@test
def capture_journal_datetree(o):
    # A journal like Doom: in journal.org under the year/month/day tree
    o.k._send("keys", ["<space>", "c", "j"])
    o.k.wait(lambda: o.k.bufname() == "*celorga-capture*", what="capture screen")
    o.k.type("Ran\n5 km")
    o.k.keys("<a-ret>")
    o.wait_file("journal.org", lambda t: "CAPTURED: [" in t, "written to the journal")
    now = datetime.date.today()
    contains("* %d\n** %s\n*** %s\n**** Ran\nCAPTURED: [%s " % (
        now.year, now.strftime("%Y-%m %B"), now.strftime("%Y-%m-%d %A"), today()),
        o.read("journal.org"), "datetree")
    contains("5 km", o.read("journal.org"), "body")
    o.k.wait(lambda: o.k.bufname() == "a.org", what="back")
capture_journal_datetree.files = {"a.org": "* A\n"}


# --- agenda --------------------------------------------------------------------

def agenda_line(o, part):
    lines = o.k.buffer_text().split("\n")
    for i, l in enumerate(lines):
        if part in l:
            return i + 1
    raise AssertionError("not in the agenda: %r\n%s" % (part, "\n".join(lines)))


@test
def agenda_todo_archive_filter(o):
    o.k.keys("<space>", "a")
    o.k.wait(lambda: o.k.bufname() == "*celorga-agenda*", what="agenda")
    o.k.wait(lambda: "Second" in o.k.buffer_text(), what="items")
    o.k.keys(*str(agenda_line(o, "First")), "g", "t")
    o.wait_file("a.org", lambda t: "IN_PROGRESS First" in t, "t in the agenda")
    o.k.wait(lambda: "IN_PROGRESS First" in o.k.buffer_text(), what="agenda refreshed")
    o.k.keys(*str(agenda_line(o, "Second")), "g", "$", wait=0.5)
    o.k.keys("y")
    o.k.wait(lambda: o.exists("a.org_archive"), what="archive file")
    o.k.wait(lambda: "Second" not in o.k.buffer_text(), what="gone from the agenda")
    contains("* TODO Second", o.read("a.org_archive"), "in the archive")
    o.k.keys("/", wait=0.4)
    o.k.type("home")
    o.k.keys("<ret>")
    o.k.wait(lambda: "filter :home:" in o.k.buffer_text(), what="filter")
    if "First" in o.k.buffer_text():
        raise AssertionError("filter not applied")
agenda_todo_archive_filter.files = {
    "a.org": "* TODO First\nSCHEDULED: <%s>\n* TODO Second\nSCHEDULED: <%s>\n" % (today(), today()),
    "b.org": "* TODO At home :home:\nSCHEDULED: <%s>\n" % today(),
}


@test
def agenda_leaves_unsaved_file_alone(o):
    o.k.keys("2", "g", "o", wait=0.2)
    o.k.type("new line")
    o.k.keys("<esc>", "<space>", "a")
    o.k.wait(lambda: "First" in o.k.buffer_text(), what="agenda")
    o.k.keys(*str(agenda_line(o, "First")), "g", "t", wait=1.5)
    contains("unsaved changes", o.k.status, "warning")
    eq("* TODO First\nSCHEDULED: <%s>\n" % today(), o.read("a.org"), "disk unchanged")
agenda_leaves_unsaved_file_alone.files = {
    "a.org": "* TODO First\nSCHEDULED: <%s>\n" % today()}
agenda_leaves_unsaved_file_alone.edit = "a.org"


@test
def agenda_menu_done_note_and_return(o):
    o.k.keys("<space>", "a")
    o.k.wait(lambda: "First" in o.k.buffer_text(), what="agenda")
    o.k.keys(*str(agenda_line(o, "First")), "g", wait=0.3)
    o.k._send("keys", ["<space>", "m", "t", "d", "o", "k", "<a-ret>"])
    o.wait_file("a.org", lambda t: "LOGBOOK" in t, "note written")
    contains("* DONE First\n", o.read("a.org"), "DONE")
    contains("  ok\n", o.read("a.org"), "note")
    o.k.wait(lambda: o.k.bufname() == "*celorga-agenda*", what="back in the agenda")
    o.k.wait(lambda: "DONE First" in o.k.buffer_text(), what="agenda refreshed")
agenda_menu_done_note_and_return.files = {"a.org": "* TODO First\nSCHEDULED: <%s>\n" % today()}


@test
def agenda_schedule_and_refile(o):
    o.k.keys("<space>", "a")
    o.k.wait(lambda: "First" in o.k.buffer_text(), what="agenda")
    o.k.keys(*str(agenda_line(o, "First")), "g", "<space>", "m", "d", "s", wait=0.5)
    o.k.type("2026-12-01")
    o.k.keys("<ret>")
    o.wait_file("a.org", lambda t: "2026-12-01" in t, "scheduled from the agenda")
    eq("* TODO First\nSCHEDULED: <2026-12-01 Tue>\n* Target\n", o.read("a.org"), "one SCHEDULED")
    o.k.keys("<space>", "m", "T")
    o.k.wait(lambda: "First" in o.k.buffer_text() and "Open TODOs" in o.k.buffer_text(), what="TODO list")
    o.k.keys(*str(agenda_line(o, "First")), "g", "<space>", "m", "r", "r", wait=1.5)
    o.k.type("Target")
    o.k.keys("<tab>", wait=0.3)
    o.k.keys("<ret>")
    o.wait_file("a.org", lambda t: "** TODO First" in t, "refile from the agenda")
agenda_schedule_and_refile.files = {"a.org": "* TODO First\nSCHEDULED: <%s>\n* Target\n" % today()}


@test
def archive_cancel_and_confirm(o):
    o.k.keys("2", "g", "<space>", "m", "A", wait=0.8)
    contains("y: archive", o.k.info or "", "confirmation box")
    o.k.keys("n", wait=0.8)
    eq("* DONE Finished\nbody\n* Left\n", o.read("a.org"), "cancelled: unchanged")
    o.k.keys("2", "g", "<space>", "m", "A", wait=0.8)
    o.k.keys("y")
    o.k.wait(lambda: o.exists("a.org_archive"), what="archived")
    o.wait_file("a.org", lambda t: t == "* Left\n", "gone from the source")
    o.k.wait(lambda: o.k.buffer_text() == "* Left\n", what="buffer reloaded")
archive_cancel_and_confirm.files = {"a.org": "* DONE Finished\nbody\n* Left\n"}


@test
def archive_target_from_archive_line(o):
    # Emacs #+ARCHIVE: celorga does not read it; the plugin reads it and makes the directory
    o.k.keys("2", "g", "<space>", "m", "A", wait=0.8)
    contains("-> archive/a.org_archive", o.k.info or "", "target in the confirmation box")
    o.k.keys("y")
    o.k.wait(lambda: o.exists("archive/a.org_archive"), what="archived into the subdirectory")
    contains("* DONE Finished\n", o.read("archive/a.org_archive"), "in the archive")
    o.wait_file("a.org", lambda t: t == "#+ARCHIVE: archive/%s_archive::\n* Left\n", "gone from the source")
    if o.exists("a.org_archive"):
        raise AssertionError("also written to the default place")
    o.k.wait(lambda: "archive/a.org_archive" in o.k.status, what="message")
archive_target_from_archive_line.files = {"a.org": "#+ARCHIVE: archive/%s_archive::\n* DONE Finished\n* Left\n"}


@test
def date_timestamp(o):
    o.k.keys("2", "g", "g", "l", "l", "<space>", "m", "d", "t", wait=0.5)
    o.k.type("2026-12-01 9:30")
    o.k.keys("<ret>", wait=0.5)
    eq("* A\nnote<2026-12-01 Tue 09:30>\n", o.k.buffer_text(), "stamp before the cursor")
date_timestamp.files = {"a.org": "* A\nnote\n"}


@test
def filetype_extensions(o):
    # .org, .org2 and archive files are org files (filetype org2: the upstream
    # compatibility name, giallo and kak-lsp map by it). The Celorga rename broke this pattern once.
    for name in ("a.org2", "b.org_archive", "c.org2_archive", "d.org"):
        o.k.run("edit %s" % name)
        o.k.wait(lambda: o.k.bufname() == name, what=name)
        eq("org2", o.k.query("%opt{filetype}"), name)
filetype_extensions.files = {"a.org2": "* A\n", "b.org_archive": "* B\n", "c.org2_archive": "* C\n", "d.org": "* D\n"}
filetype_extensions.edit = "d.org"


@test
def directory_tilde(o):
    o.k.run("set-option global celorga_directory ~/org-test-dir")
    eq(os.path.expanduser("~/org-test-dir"), o.k.query("%opt{celorga_directory}"), "~ expanded")
directory_tilde.files = {"a.org": "* A\n"}


@test
def giallo_recolors_changed_line(o):
    # giallo left lines changed by edit! without colors; the plugin introduces
    # the buffer to giallo again (celorga-refresh-highlight).
    if not FULL:
        return
    def colored():
        colors = {f for t, f in o.k.screen_line(0)[1:] if t.strip()}
        return len(colors) >= 2          # an uncolored line is one atom, one color
    o.k.wait(colored, timeout=10, what="first colors")
    for mark in ["[-]", "[X]", "[ ]"]:
        o.k.keys("2", "g", wait=0.5)
        o.k.keys("<ret>", wait=0)
        o.k.wait(lambda: mark in "".join(t for t, _ in o.k.screen_line(1)), what="toggle " + mark)
        o.k.wait(colored, timeout=1.5, what="heading colored again " + mark)
giallo_recolors_changed_line.files = {"a.org": "* TODO Shopping [/]\n- [ ] bread\n- [ ] milk\n"}


def no_hook_errors(o):
    # One bad line in a hook silently skips the rest (e.g. an unquoted regex
    # with a space): only *debug* shows it. Errors of giallo itself excluded.
    bad = [l for l in o.k.debug_log().splitlines()
           if "error running hook" in l and "/giallo" not in l]
    if bad:
        raise AssertionError("\n".join(bad))


def line_of(o, part):
    for i, l in enumerate(o.k.buffer_text().split("\n")):
        if part in l:
            return i + 1
    raise AssertionError("not on the screen: %r" % part)


FOCUS = "* Project\n** TODO Task [/]\n- [X] one\n- [ ] two\n- [ ] three\n*** TODO Sub\n"


@test
def focus_open_and_checkbox(o):
    o.k.keys("3", "g", "<space>", "m", "F")
    o.k.wait(lambda: o.k.bufname() == "*celorga-focus*", what="focus screen")
    contains("CHECKLIST 1/3", o.k.buffer_text(), "checklist")
    contains("PROGRESS  [███████░░░░░░░░░░░░░] 1/3", o.k.buffer_text(), "cookie bar")
    eq(line_of(o, "[ ] two"), o.k.cursor_line(), "cursor on the first unchecked item")
    o.k.keys("<ret>")
    o.wait_file("a.org", lambda t: "- [-] two" in t, "checkbox cycled")
    o.k.wait(lambda: "[-] two" in o.k.buffer_text(), what="screen refreshed")
    contains("** TODO Task [1/3]", o.read("a.org"), "cookie")
    o.k.keys("<ret>")
    o.wait_file("a.org", lambda t: "- [X] two" in t, "checked")
    o.k.wait(lambda: "] 2/3" in o.k.buffer_text(), what="bar updated")
    contains("PROGRESS  [█████████████░░░░░░░] 2/3", o.k.buffer_text(), "cookie bar 2/3")
    contains("** TODO Task [2/3]", o.read("a.org"), "cookie in the file")
    o.k.keys("<tab>", wait=0.4)
    eq(line_of(o, "[ ] three"), o.k.cursor_line(), "<tab> next item")
    no_hook_errors(o)
focus_open_and_checkbox.files = {"a.org": FOCUS}


@test
def focus_note_and_done(o):
    o.k.keys("2", "g", "<space>", "m", "F")
    o.k.wait(lambda: o.k.bufname() == "*celorga-focus*", what="focus screen")
    o.k._send("keys", ["n", "m", "i", "d", "<space>", "n", "o", "t", "e", "<a-ret>"])
    o.wait_file("a.org", lambda t: "Note taken on" in t, "note written")
    o.k.wait(lambda: o.k.bufname() == "*celorga-focus*" and "mid note" in o.k.buffer_text(),
             what="back on the focus screen, the note in LOG")
    o.k._send("keys", ["d", "o", "v", "e", "r", "<a-ret>"])
    o.wait_file("a.org", lambda t: "CLOSING NOTE" in t, "closing note")
    contains("** DONE Task", o.read("a.org"), "DONE")
    o.k.wait(lambda: o.k.bufname() == "*celorga-focus*" and "DONE Task" in o.k.buffer_text(),
             what="DONE on the screen")
focus_note_and_done.files = {"a.org": FOCUS}


@test
def focus_subtask_parent_and_file(o):
    o.k.keys("2", "g", "<space>", "m", "F")
    o.k.wait(lambda: o.k.bufname() == "*celorga-focus*", what="focus screen")
    o.k.keys(*str(line_of(o, "TODO Sub")), "g", "F")
    o.k.wait(lambda: "Project › Task" in o.k.buffer_text(), what="F: the screen of the subtask")
    o.k.keys("u")
    o.k.wait(lambda: "CHECKLIST" in o.k.buffer_text(), what="back to the parent task")
    o.k.keys(*str(line_of(o, "[ ] three")), "g", "o")
    o.k.wait(lambda: o.k.bufname() == "a.org", what="opened in the file")
    eq(5, o.k.cursor_line(), "the line of the item")
focus_subtask_parent_and_file.files = {"a.org": FOCUS}


@test
def focus_from_agenda_no_errors(o):
    o.k.keys("<space>", "a")
    o.k.wait(lambda: "Task" in o.k.buffer_text(), what="agenda")
    o.k.keys(*str(agenda_line(o, "Task")), "g", "F")
    o.k.wait(lambda: o.k.bufname() == "*celorga-focus*", what="focus screen")
    contains("TODO Task", o.k.buffer_text(), "the screen of the item")
    o.k.keys("q", "<space>", "m", ".", wait=1)
    no_hook_errors(o)
focus_from_agenda_no_errors.files = {
    "a.org": "* TODO Task\nSCHEDULED: <%s>\n- [ ] one\n" % today()}


@test
def focus_ret_finishes_and_reopens(o):
    # Like <ret> in the org file: on a subtask and on the heading line an open
    # task becomes DONE (note screen), a finished one TODO again.
    o.k.keys("2", "g", "<space>", "m", "F")
    o.k.wait(lambda: o.k.bufname() == "*celorga-focus*", what="focus screen")
    o.k.keys(*str(line_of(o, "TODO Sub")), "g", "<ret>")
    o.k.wait(lambda: o.k.bufname() == "*celorga-note*", what="note screen")
    o.k.type("sub done")
    o.k.keys("<a-ret>")
    o.wait_file("a.org", lambda t: "*** DONE Sub" in t and "sub done" in t, "subtask done, note written")
    o.k.wait(lambda: o.k.bufname() == "*celorga-focus*" and "DONE Sub" in o.k.buffer_text(),
             what="back on the focus screen")
    o.k.keys(*str(line_of(o, "DONE Sub")), "g", "<ret>")
    o.wait_file("a.org", lambda t: "*** TODO Sub" in t, "subtask reopened")
    if "CLOSED" in o.read("a.org"):
        raise AssertionError("CLOSED stayed:\n" + o.read("a.org"))
    o.k.wait(lambda: "TODO Sub" in o.k.buffer_text(), what="screen refreshed")
    eq("*celorga-focus*", o.k.bufname(), "no note screen when reopening")
    o.k.keys("2", "g", "<ret>")
    o.k.wait(lambda: o.k.bufname() == "*celorga-note*", what="<ret> on the heading: note screen")
    o.k.keys("<esc>", ":", "db!", "<ret>")
    o.wait_file("a.org", lambda t: "** DONE Task" in t, "<ret> on the heading finished the task")
focus_ret_finishes_and_reopens.files = {"a.org": FOCUS}


@test
def effort_in_focus_file_and_agenda(o):
    o.k.keys("2", "g", "<space>", "m", "F")
    o.k.wait(lambda: o.k.bufname() == "*celorga-focus*", what="focus screen")
    contains("— (set with e)", o.k.buffer_text(), "hint without effort")
    o.k.keys("e", wait=0.5)
    o.k.type("1:30")
    o.k.keys("<ret>")
    o.wait_file("a.org", lambda t: ":EFFORT: 1:30" in t, "effort written")
    o.k.wait(lambda: "0m / 1h30m" in o.k.buffer_text(), what="effort bar")
    contains("** TODO Task [/]\nSCHEDULED: <%s>\n:PROPERTIES:\n:EFFORT: 1:30\n:END:\n" % today(),
             o.read("a.org"), "drawer after the planning")
    # in the org file <space> m c e (Doom SPC m c e) changes the existing one
    o.k.keys("q", wait=0.3)
    o.k.keys("2", "g", "<space>", "m", "c", "e", wait=0.5)
    o.k.type("45m")
    o.k.keys("<ret>")
    o.wait_file("a.org", lambda t: ":EFFORT: 0:45" in t, "effort changed from the file")
    # e in the agenda
    o.k.keys("<space>", "a")
    o.k.wait(lambda: "Task" in o.k.buffer_text(), what="agenda")
    o.k.keys(*str(agenda_line(o, "Task")), "g", "e", wait=0.5)
    o.k.type("2h")
    o.k.keys("<ret>")
    o.wait_file("a.org", lambda t: ":EFFORT: 2:00" in t, "effort from the agenda")
    o.k.wait(lambda: "0m / 2h" in o.k.buffer_text(), what="effort bar in the agenda")
    no_hook_errors(o)
effort_in_focus_file_and_agenda.files = {
    "a.org": "* Project\n** TODO Task [/]\nSCHEDULED: <%s>\n- [X] one\n- [ ] two\n" % today()}


def color_of(o, part, atom):
    """The foreground color of the piece containing atom on the screen line
    containing part (None when the line has no such piece)."""
    n = 0
    while True:
        try:
            line = o.k.screen_line(n)
        except IndexError:
            raise AssertionError("not on the screen: %r" % part)
        if part in "".join(t for t, _ in line):
            return next((fg for t, fg in line if atom in t), None)
        n += 1


@test
def progress_colors(o):
    # Checklist bar and percentage: 0-24% red, 25-74% yellow, 75-99% green, 100% blue
    expected = {"0/4 0%": ("red", None), "1/4 25%": ("yellow", "yellow"),
                "3/4 75%": ("green", "green"), "4/4 100%": ("blue", "blue")}
    def got():
        return {p: (color_of(o, p, p.split()[1]), color_of(o, p, "█")) for p in expected}
    o.k.keys("<space>", "a")
    o.k.wait(lambda: o.k.bufname() == "*celorga-agenda*", what="agenda")
    try:
        o.k.wait(lambda: got() == expected, what="agenda colors")
    except TimeoutError:
        eq(expected, got(), "agenda colors")
    o.k.keys(*str(agenda_line(o, "Complete")), "g", "F")
    o.k.wait(lambda: o.k.bufname() == "*celorga-focus*", what="focus screen")
    o.k.wait(lambda: color_of(o, "PROGRESS", "█") == "blue", what="blue bar on the focus screen")
    eq("blue", color_of(o, "PROGRESS", "100%"), "percentage on the focus screen")
    contains("45m / 1h  75%", o.k.buffer_text(), "effort line")
    if color_of(o, "EFFORT", "75%") == "green":
        raise AssertionError("the effort bar got the progress colors")
    no_hook_errors(o)


@test
def cookie_bars_in_file(o):
    # [1/4] shows as "███░░░░░░░ 1/4" (yellow), the text in the file stays;
    # checking boxes updates the bar, blue once everything is done.
    def bar(n):
        return [(t.strip(), fg) for t, fg in o.k.screen_line(n) if t.strip("█░ ") == "" or "/" in t or "%" in t]
    def screen(n):
        return "".join(t for t, _ in o.k.screen_line(n))
    try:
        o.k.wait(lambda: bar(0) == [("███", "yellow"), ("░░░░░░░", "bright-black"), ("1/4", "yellow")],
                 what="first bar")
    except TimeoutError:
        eq([("███", "yellow"), ("░░░░░░░", "bright-black"), ("1/4", "yellow")], bar(0), "first bar")
    eq([("█████", "yellow"), ("░░░░░", "bright-black"), ("50%", "yellow")], bar(5), "percentage cookie")
    contains("Empty [/]", screen(8), "an empty cookie stays as it is")
    # the whole line: a shifted column would leave a "[" or "]" behind; the
    # Turkish letters are two bytes each and shift the byte column
    for n, end in ((0, "* TODO Project ███░░░░░░░ 1/4"), (9, "* TODO Çiçekçi ğüşıöç █████░░░░░ 1/2 :home:")):
        if not screen(n).rstrip("\n").endswith(end):
            raise AssertionError("line %d: %r" % (n, screen(n)))
    for n in ("3", "4", "5"):
        o.k.keys(n, "g", "<space>", "m", "x", wait=0.3)
        o.wait_file("a.org", lambda t, n=n: "- [X] " + "bcd"[int(n) - 3] in t, "checked " + n)
    o.wait_file("a.org", lambda t: "* TODO Project [4/4]" in t, "cookie in the file")
    o.k.wait(lambda: bar(0) == [("██████████", "blue"), ("4/4", "blue")], what="blue when done")
    no_hook_errors(o)
cookie_bars_in_file.files = {"a.org": "* TODO Project [1/4]\n- [X] a\n- [ ] b\n- [ ] c\n- [ ] d\n"
                                      "* TODO Percent [50%]\n- [X] e\n- [ ] f\n* TODO Empty [/]\n"
                                      "* TODO Çiçekçi ğüşıöç [1/2] :home:\n- [X] x\n- [ ] y\n"}


def _progress(name, n, extra=""):
    return ("* TODO %s [/]\nSCHEDULED: <%s>\n%s" % (name, today(), extra)
            + "".join("- [%s] m%d\n" % ("X" if i < n else " ", i) for i in range(4)))


progress_colors.files = {"a.org": _progress("Zero", 0) + _progress("Quarter", 1) + _progress("Most", 3)
                         + _progress("Complete", 4, ":PROPERTIES:\n:Effort: 1:00\n:END:\n:LOGBOOK:\n"
                                     "CLOCK: [2026-09-30 Wed 10:00]--[2026-09-30 Wed 10:45] =>  0:45\n:END:\n")}


# --- languages -----------------------------------------------------------------

@test
def turkish_menus_messages_and_screens(o):
    # celorga_lang tr: menus, messages and screens in Turkish (lang/tr.tsv)
    o.k.keys("<space>", "m", wait=0.5)
    contains("TODO durumu", o.k.info or "", "menu")
    o.k.keys("<esc>", wait=0.3)
    o.k.keys("5", "g", "<ret>", wait=0.8)
    contains("tekrar eden tarih yok", o.k.status, "message")
    o.k.keys("<space>", "a")
    o.k.wait(lambda: o.k.bufname() == "*celorga-agenda*", what="agenda")
    contains("Ajanda · ", o.k.buffer_text(), "agenda title")
    contains(" · bugün", o.k.buffer_text(), "today")
    o.k.keys(*str(agenda_line(o, "Görev")), "g", "F")
    o.k.wait(lambda: o.k.bufname() == "*celorga-focus*", what="focus screen")
    contains("İLERLEME  [██████████░░░░░░░░░░] 1/2  %50", o.k.buffer_text(), "focus screen")
    o.k.wait(lambda: color_of(o, "İLERLEME", "%50") == "yellow", what="percentage colored in Turkish form")
    no_hook_errors(o)
turkish_menus_messages_and_screens.files = {
    "a.org": "* TODO Görev [/]\nSCHEDULED: <%s>\n- [X] bir\n- [ ] iki\n* Not\n" % today()}
turkish_menus_messages_and_screens.lang = "tr"


@test
def language_switch_live(o):
    # The language changes in a running session: the menus and the cookie bars follow.
    def percent():
        return [t.strip() for t, _ in o.k.screen_line(0) if "%" in t]
    o.k.wait(lambda: percent() == ["50%"], what="English percentage")
    o.k.run("set-option global celorga_lang tr")
    o.k.keys("j", "k", wait=0.3)                      # NormalIdle redraws the bars
    o.k.wait(lambda: percent() == ["%50"], what="Turkish percentage")
    o.k.keys("<space>", "m", wait=0.5)
    contains("TODO durumu", o.k.info or "", "menu in Turkish")
    o.k.keys("<esc>", wait=0.3)
    no_hook_errors(o)
language_switch_live.files = {"a.org": "* TODO Percent [50%]\n- [X] a\n- [ ] b\n"}


def main():
    pick = sys.argv[1:] or [""]
    passed = failed = 0
    for fn in TESTS:
        if not any(s in fn.__name__ for s in pick):
            continue
        edit = getattr(fn, "edit", "a.org")
        o = None
        t0 = time.time()
        try:
            o = Env(fn.files, edit=edit, lang=getattr(fn, "lang", "en"))   # a setup error fails this test too
            fn(o)
            passed += 1
            print("  ok    %-48s %.1fs" % (fn.__name__, time.time() - t0))
        except Exception as e:
            failed += 1
            msg = str(e) if isinstance(e, (AssertionError, TimeoutError)) else traceback.format_exc()
            print("  FAIL  %-48s %s" % (fn.__name__, msg.strip().replace("\n", "\n        ")))
        finally:
            if o:
                o.close()
    print("e2e: %d passed, %d failed" % (passed, failed))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
