# kakoune-celorga

> [!NOTE]
> **Archived on 2026-12-06; no longer maintained.** I now use
> [org-lsp](https://github.com/kristijanhusak/org-lsp) for Org in Kakoune.
> See [Status: archived](#status-archived) for why, and for where this plugin
> did well and where it fell short.

Org mode in [Kakoune](https://kakoune.org), built on the
[Celorga](https://github.com/aviaviavi/celorga) CLI: a weekly agenda, TODO
states, checklists with progress bars, dates with repeaters, capture, refile,
archive, an outline and a focus screen for a single task. The keys follow the
Doom Emacs localleader bindings, and the files stay what Emacs and the
[Bloom](https://github.com/rrajath/bloom) phone app (formerly Grove) expect,
so the same org directory can be used from all three.

```
╭────────────────────────────────────────────────────────────────────╮
│ Agenda · 1 – 7 October 2026                                        │
╰────────────────────────────────────────────────────────────────────╯
 ▌Thursday 1 October · today
   14:00        IN_PROGRESS Timed meeting                 :work:  work
                TODO Write the report              :work:report:  work
   3d overdue   TODO Overdue deadline                     :work:  work
   2d late      TODO Pay the bill                         :home:  home
   in 3d        TODO Hand in                              :work:  work
 ▌Friday 2 October
   09:30        TODO Appendix table                :work:report:  work
                CANCELED Dentist                          :home:  home
```

```
╭────────────────────────────────────────────────────────────────────╮
│ IN_PROGRESS Plan the birthday party              14:22 · Fri 9 Oct │
╰────────────────────────────────────────────────────────────────────╯
  PATH      focus.org › Personal                          :home:party:
  PROGRESS  [██████████░░░░░░░░░░] 2/4  50%
  PLAN      today 14:00–16:00
  DEADLINE  Mon 12 Oct (3 days left)
  EFFORT    [█████████░░░░░░░░░░░] 55m / 2h  46%

┌─ CHECKLIST 2/4 ────────────────────────────────────────────────────┐
│ [X] Guest list                                                     │
│ [X] Café booking                                                   │
│ [ ] Order the cake                                                 │
└────────────────────────────────────────────────────────────────────┘
```

Celorga does the org work (parsing, the agenda, TODO changes, planning,
checkboxes, archive, refile, capture). The plugin adds the Kakoune side and
fills a few gaps with small POSIX shell, awk and jq scripts, each of them
testable without Kakoune.

## Status: archived

This was my everyday Org setup in Kakoune from September to November 2026.
In November I moved to [org-lsp](https://github.com/kristijanhusak/org-lsp),
a language server that does Org as Emacs does, which Kakoune reaches through
[kakoune-lsp](https://github.com/kakoune-lsp/kakoune-lsp). The code here is
as it was last used (Celorga 0.10.0, Kakoune 2026.05.21); only the
documentation changed for the archive.

### Where it did well

- **Screens made for reading.** The framed agenda and the focus screen above,
  with bars for checklists and effort, days left and days late, read better
  than Emacs' plain agenda, which org-lsp reproduces.
- **Doom Emacs keys**, `<ret>` that does the obvious thing at the cursor, and a
  date prompt that shows the date it resolves to while you type.
- **Languages.** Menus, messages and screens, day and month names included,
  come from a catalog (Turkish ships with it), switchable in a running session
  and independent of the system locale. org-lsp writes Emacs' English agenda
  and has no option for day or month names.
- **One org directory for Emacs, Kakoune and a phone.** Repeating tasks follow
  the rules of the [Bloom](https://github.com/rrajath/bloom) Android app, so a
  task finished on the phone and one finished in Kakoune end up the same
  (`+1m` from 31 January gives 28 February, as in Bloom; Emacs gives 3 March).
- **Tested without an editor.** Every script runs without Kakoune; 275 script
  checks and 41 end-to-end tests that drive a real Kakoune through its JSON UI.

### Where it fell short

- **Org written twice.** Celorga does the Org work, but ten of its gaps needed
  workarounds in the plugin's shell and awk scripts: repeaters, the planning
  line, tag inheritance, archive targets ([below](#workarounds),
  [docs/celorga-issues.md](docs/celorga-issues.md)). Each workaround is Org
  logic written a second time, free to drift from Emacs and from Celorga.
- **Gaps it could not fill.** No clocking in and out (C6); the agenda leaves
  out headings without a TODO keyword and plain timestamps (C9).
- **A slice of Org.** Agenda, TODO states, checklists, planning, capture,
  refile, archive and an outline. Tables, footnotes, following links, code
  blocks and export were out of reach.
- **Slow steps.** Every action starts Celorga, a Node.js program, as a new
  process, often followed by jq and awk: about 65 ms just to start, and
  130–190 ms for a week's agenda of my files, which org-lsp writes in 5–7 ms
  (and in the editor its server is already running).
- **Upkeep.** 2,864 lines of kakscript, POSIX shell and awk, and 1,810 lines of
  tests, to keep in step with a CLI before 1.0 that changed its name midway
  ([below](#the-name-org2)).
- **Kakoune only.** None of it helps in another editor, while org-lsp's server
  and configuration are shared by every editor it supports, and by AI
  assistants through its MCP server.

### What I use instead

org-lsp keeps all of Org in its server and checks each command against Emacs.
In Kakoune it needs a patch to kakoune-lsp (for `window/showDocument` and the
server's own messages) and a plugin of a few hundred lines that maps its
highlighting and keys, asks its questions with Kakoune prompts and shows the
agenda's days in Turkish. What I gave up: the framed screens, the focus
screen, Bloom's repeater rules (org-lsp follows Emacs), and Turkish beyond the
agenda.

### The name org2

Celorga was called org2 until October 2026 (npm `@aviaviavi/org2`) and keeps
`org2` as the name of its file type, its grammar and an alias of its commands.
That is why Org buffers here have the filetype `org2` and giallo needs the
grammar as `org2.json`, and why I called this plugin "org2".

## Requirements

- Kakoune with `<space>` as the user-mode key (tested with 2026.05.21)
- [Celorga](https://celorga.io) 0.10.0 or newer: `npm install -g celorga`
- `jq`, GNU awk, GNU `date` and `sed` (developed on Linux; other systems untested)
- optional: [giallo.kak](https://github.com/yukaii/giallo.kak) for syntax
  highlighting, [kak-lsp](https://github.com/kakoune-lsp/kakoune-lsp) for
  `celorga-lsp`

## Install

Clone into your autoload directory:

```sh
git clone https://github.com/cakarnaut/kakoune-celorga ~/.config/kak/autoload/kakoune-celorga
```

(When you create `~/.config/kak/autoload` yourself, Kakoune stops loading its
own scripts from the system directory; link them in, e.g.
`ln -s /usr/share/kak/autoload ~/.config/kak/autoload/standard-library`.)

Then in your `kakrc`:

```kak
set-option global celorga_directory ~/org     # like Emacs org-directory
```

Highlighting comes from Celorga's TextMate grammar, which giallo needs as
`org2.json` (the file name is the language name the plugin asks for):

```sh
curl -o ~/.config/giallo.kak/grammars/org2.json \
  https://raw.githubusercontent.com/aviaviavi/celorga/main/editors/vscode-org2/syntaxes/org2.tmLanguage.json
```

With kak-lsp installed, org buffers get `celorga-lsp` without further setup.
Everything works without giallo and kak-lsp too.

Org files are `*.org`, `*.org2` and archive files (`*.org_archive`). Their
filetype is `org2`, the name Celorga's grammar and server use.

## Options

| option | default | |
|---|---|---|
| `celorga_directory` | `~/org` | root of the org files; the agenda, the TODO list and refile scan it with its subdirectories |
| `celorga_capture_file` | `<directory>/inbox.org` | where capture writes |
| `celorga_journal_file` | `<directory>/journal.org` | where the journal capture writes (year/month/day tree) |
| `celorga_agenda_span` | `7` | days in the agenda |
| `celorga_lang` | `en` | language of menus, messages and screens: `en` or `tr` |

## Keys

Everywhere:

| key | |
|---|---|
| `<space> a` | agenda |
| `<space> c t` / `n` / `j` | capture a task / a note / a journal entry |

In an org file (`<space> m` is Doom's `SPC m`):

| key | |
|---|---|
| `<ret>` | cycle a checkbox; finish a task (DONE, asks for a note), reopen a finished one; on a heading without a keyword, move its repeating date on |
| `<c-ret>` | new item or heading below (in tmux: `set -s extended-keys on`) |
| `<space> m t` + `t` `s` `d` `k` | TODO, IN_PROGRESS, DONE, CANCELED |
| `<space> m x` | check / uncheck a checkbox |
| `<space> m d` + `s` `d` `t` `T` | schedule, deadline, active / inactive timestamp |
| `<space> m d r` | remove the repeater (the task becomes a one-off) |
| `<space> m s` + `h` `l` `j` `k` | promote, demote, move the subtree down / up |
| `<space> m A` | archive the subtree (asks first) |
| `<space> m r r` | refile the subtree under another heading |
| `<space> m T` | all open TODOs |
| `<space> m .` | outline |
| `<space> m F` | focus screen |
| `<space> m N` | add a note to the LOGBOOK |
| `<space> m c e` | set the effort |

The date prompt reads like Emacs' and shows the resolved date while you type:
`+3`, `-2`, `+2w`, `+1m`, `fri`, `10-09`, `9` (the 9th), `tomorrow`, `.`
(today), and a time at the end (`fri 10:00`) for timestamps. Effort takes
`1:30`, `90`, `90m`, `1.5h`, `1h30`.

Capture opens a scratch buffer: line 1 is the heading, the rest the body;
`<a-ret>` saves, `:db!` cancels. The note screen works the same way.

In the agenda: `<ret>` go to the item, `t` advance its TODO state, `$`
archive, `F` focus screen, `e` effort, `/` tag filter, `f` / `b` next /
previous week, `.` this week, `r` refresh, `q` close; `<space> m ...` works on
the item under the cursor.

On the focus screen: `<ret>` cycles a checklist item or finishes / reopens a
(sub)task, `<tab>` / `<s-tab>` jump between checklist items, `F` opens a
subtask, `u` the parent, `t` `d` `e` `n` as above, `o` opens the line in the
file, `r` refreshes, `q` closes.

In the outline: `<ret>` go, `<tab>` fold / unfold the children, `<s-tab>`
cycle the levels (1, 2, 3, all).

## Repeating tasks

Finishing a task with a repeater (`<2026-10-01 Thu +1d>`) does what Emacs and
Bloom do: the task stays open, the repeating dates move on, a
`- State "DONE" from "TODO" [..]` line goes to the top of the LOGBOOK and
`:LAST_REPEAT:` is set. The rules are those of Bloom (the comments in the code
call it by its former name, Grove), so a task finished on the phone and one
finished in Kakoune end up the same:

- `+1d` moves once, `++1d` to the first repeat after today, `.+1d` from today
- units `h d w m y`; `+1m` from Jan 31 gives Feb 28 (Emacs would give Mar 3)
- time, time range, warning (`-3d`) and habit (`/3d`) stay
- a heading without a keyword is an event: `<ret>` only moves its dates

The agenda shows repeating items the way Emacs does: on past days only on the
base date, today once as late, in the future at every repeat.

## Workarounds

A few things Celorga 0.10.0 does not do, which the plugin works around. Each
is written up as an issue in [docs/celorga-issues.md](docs/celorga-issues.md)
(by its label); they were never filed upstream:

- **C1, C7** – repeaters do not advance when a task is done, and `plan set`
  drops the time, repeater and warning of a stamp: `celorga-repeat.sh`
- **C3, C5** – `SCHEDULED:<` without a space, and a `CLOSED:` on the line of
  `SCHEDULED:` loses the dates when the task is reopened:
  `celorga-fix-planning.sh` (it also writes the planning on one line with an
  inactive `CLOSED:`, the way Emacs and Bloom read it)
- **C4** – no tag inheritance, `#+FILETAGS` ignored: `celorga-tags.sh`
- **C8** – `#+ARCHIVE:` is not read, and a missing archive directory is an
  error: `celorga-archive-target.sh`
- **C10** – capture writes an active `CAPTURED:` stamp, which Emacs and Bloom
  show as an agenda event: the plugin makes it inactive

Out of the plugin's reach: clocking in and out (C6; the effort bar sums
existing `CLOCK:` lines), and agenda entries for headings without a keyword
or for plain timestamps (C9).

## Languages

Menus, messages and screens come from `lang/<lang>.tsv` (`key<TAB>text`).
`set-option global celorga_lang tr` switches to Turkish, also in a running
session. For another language copy `lang/en.tsv` to `lang/<code>.tsv` and
translate the second column; missing keys fall back to English, and
`tests/lang-test.sh` checks that the catalogs match the code. Day and month
names come from the catalog too, not from the system locale. The date prompt
accepts English and Turkish words.

## Tests

```sh
sh tests/run.sh          # everything (needs celorga, jq, gawk; the end-to-end part python3 and kak)
sh tests/run.sh quick    # the script tests only
```

The end-to-end tests drive a real Kakoune through its JSON UI with the plugin
alone (`kak -n`); `CELORGA_E2E_FULL=1` runs them with your whole
configuration. Screen tests compare with `tests/golden/`; after an intended
change, `UPDATE=1 sh tests/agenda-test.sh` writes them again.

## License

Apache-2.0, like Celorga.
