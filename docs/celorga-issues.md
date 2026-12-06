# Celorga and giallo.kak issues

The gaps the plugin works around (or could not), written up as issues for
[Celorga](https://github.com/aviaviavi/celorga) and
[giallo.kak](https://github.com/yukaii/giallo.kak). The labels (`C1`, `C8`,
`G11`…) are the ones the code and the README refer to.

**They were never filed.** I wrote them while integrating Celorga, checked
each against Celorga 0.10.0 and giallo.kak 0.4.0 on 2026-10-31, and searched
upstream for duplicates the same day. Then I moved to org-lsp and no longer
needed them, so they stayed here. Celorga has kept improving since (0.10.3
when this was archived) and may have fixed some of them; anyone may check, file
or reuse them. The examples are made up.

Each section names the repository, the title and the body as it would have
been posted. They are in the order they would have been filed, those that
lose data first.

---

## C5 · aviaviavi/celorga

Title: CLOSED handling loses SCHEDULED/DEADLINE on the same line

Emacs writes CLOSED on the planning line, inactive, e.g.
`CLOSED: [2026-10-10 Sat 10:00] SCHEDULED: <2026-10-11 Sun>`. celorga treats any
line that *starts* with `CLOSED:` as if it held nothing else
(src/todo.ts, `upsertClosedPlanning` and `removeClosedPlanning`):

```org
* DONE Report
CLOSED: [2026-10-10 Sat 10:00] SCHEDULED: <2026-10-11 Sun> DEADLINE: <2026-10-12 Mon>
body
```

1. Reopen (`todo set --status todo`, also `toggle`, `in_progress`): the whole
   line is deleted, both dates are gone.
2. DONE → CANCELED: the line is replaced by `CLOSED: <2026-10-31 Sat 16:37>`,
   both dates are gone.
3. If CLOSED is not first (`SCHEDULED: <..> CLOSED: [..]`, which is what Bloom,
   formerly Grove, writes), reopening doesn't remove it at all.

All silent. Separately, when celorga closes a task it writes CLOSED on a new
line and with an active stamp:

```org
* DONE Report
SCHEDULED: <2026-10-11 Sun>
CLOSED: <2026-10-31 Sat 16:37>
```

Org (and Bloom) only read the first line after the heading as planning, so the
second line becomes body text, a LOGBOOK after it is no longer a drawer, and the
active stamp shows up as an agenda event in those tools.

Expected: only the `CLOSED: <stamp>` token is added, replaced or removed, the
rest of the line kept; CLOSED written on the existing planning line with an
inactive stamp (`[...]`).

### AI suggestion

Parse the planning line into tokens (SCHEDULED, DEADLINE, CLOSED), change the
one token, and re-render the line; drop the line only when no token remains.
Regression tests for the three cases above.

Environment: celorga 0.10.0 from npm, Linux.

(Diagnosis done with Claude Code.)

---

## C7 · aviaviavi/celorga

Title: `plan set` drops the time, repeater and warning delay of the existing stamp

```org
* TODO Morning run
SCHEDULED: <2026-10-11 Sun 07:30 +1d>
* TODO Rent
DEADLINE: <2026-10-15 Thu +1m -3d>
```

```sh
celorga plan set --kind scheduled --date 2026-10-14 --file p.org --pos 1 --apply
celorga plan set --kind deadline  --date 2026-11-01 --file p.org --pos 3 --apply
```

Actual: `SCHEDULED: <2026-10-14 Wed>` and `DEADLINE: <2026-11-01 Sun>`. `07:30`,
`+1d`, `+1m` and `-3d` are gone, so rescheduling a recurring task once silently
turns it into a one-off. (`--time` is also ignored.)

Expected (Org's `org-schedule` / `org-deadline`): the repeater and warning delay
carry over to the new date.

### AI suggestion

Change only the date (and weekday) of the existing stamp and keep the rest;
apply `--time` when given. Now that `plan cancel-repeaters` exists for removing
a repeater on purpose, keeping it by default seems the safe split.

Environment: celorga 0.10.0 from npm, Linux.

(Diagnosis done with Claude Code.)

---

## C1 · aviaviavi/celorga

Title: Repeating tasks don't advance when marked DONE (follow-up to #429)

Hi! I'm building a Kakoune integration on top of the celorga CLI, and repeating
tasks are the biggest behaviour gap I hit compared to Org mode.

#429 covered parsing repeaters and showing them in the agenda, and noted that
"completion mutation can be a later step". This is that step.

```org
* TODO Weekly report
SCHEDULED: <2026-10-01 Thu +1w>
```

```sh
celorga todo set --status done --file r.org --pos 1 --apply
```

Actual:

```org
* DONE Weekly report
SCHEDULED: <2026-10-01 Thu +1w>
CLOSED: <2026-10-31 Sat 16:25>
```

The task is closed for good; it never comes back next week. `todo toggle` does
the same.

Expected (Org's `org-auto-repeat-maybe`): the keyword goes back to TODO, every
repeating SCHEDULED/DEADLINE stamp moves forward, no CLOSED stays behind, and
the transition is logged:

```org
* TODO Weekly report
SCHEDULED: <2026-10-08 Thu +1w>
:PROPERTIES:
:LAST_REPEAT: [2026-10-31 Sat 16:25]
:END:
:LOGBOOK:
- State "DONE"       from "TODO"       [2026-10-31 Sat 16:25]
:END:
```

with the usual rules: `+1w` shifts once, `++1w` shifts until the date is in the
future, `.+1w` shifts from today. Time, time range, warning delay (`-3d`) and
habit part (`/3d`) are kept.

For what it's worth, Bloom (formerly Grove, an Android Org app that syncs plain .org files)
does exactly this in `OrgMutations.markDone`. Files edited on the phone and
through celorga should end up identical.

### AI suggestion

In `updateTodoInText` (src/todo.ts, the `targetStatus === "done" ||
"canceled"` branch), check the planning line for repeater cookies before
`upsertClosedPlanning`. When one exists: advance each repeating stamp, keep (or
restore) the previous active keyword instead of writing the done keyword, skip
CLOSED, and write the LOGBOOK state line plus `LAST_REPEAT` with an inactive
stamp. A focused regression test per repeater type (`+`, `++`, `.+`, month end)
would pin it down.

Environment: celorga 0.10.0 from npm, Linux.

(Diagnosis done with Claude Code.)

---

## C3 · aviaviavi/celorga

Title: `SCHEDULED:<...>` without a space is read but not recognized by writers

Org accepts planning keywords without a space before the timestamp, and so does
celorga's reader (agenda, compile corpus). The writers don't:

```org
* TODO Errand
SCHEDULED:<2026-09-24 Thu>
```

```sh
celorga plan set --kind scheduled --date 2026-10-09 --file a.org --pos 1 --apply
```

Actual — the old line stays, so the task shows up on two days:

```org
* TODO Errand
SCHEDULED: <2026-10-09 Fri>
SCHEDULED:<2026-09-24 Thu>
```

`todo set --status done` / `todo toggle` likewise put `CLOSED:` on a new line
above instead of joining the planning line. `celorga fmt` doesn't normalize it.

Expected: writers use the same rule as the reader (`\s*` after the colon) and
update the existing line, writing the canonical `SCHEDULED: <...>`.

### AI suggestion

Share one planning-line matcher between reader and writers (plan set, todo,
archive) instead of separate regexes that require a space.

Environment: celorga 0.10.0 from npm, Linux.

(Diagnosis done with Claude Code.)

---

## C10 · aviaviavi/celorga

Title: capture writes CAPTURED with an active timestamp

```sh
celorga capture --file inbox.org --title "Call the plumber" --template note --apply
```

```org
* Call the plumber
CAPTURED: <2026-10-31 Sat 16:30>
```

(src/captureEntry.ts, `CAPTURED: ${capturedAt}` via `formatOrgTimestamp`.)

An active timestamp in the body is an agenda entry for Emacs and for phone apps
like Bloom (formerly Grove), so every capture, including `--datetree` journal entries, shows up
as an event on the day it was captured. Emacs capture templates conventionally
use `%U` (inactive) for this.

Expected: `CAPTURED: [2026-10-31 Sat 16:30]`.

### AI suggestion

Format the capture stamp as inactive; readers that use CAPTURED can accept both.

Environment: celorga 0.10.0 from npm, Linux.

(Diagnosis done with Claude Code.)

---

## C8 · aviaviavi/celorga

Title: archive ignores `#+ARCHIVE:`; `--archive-file` fails if the directory is missing

```org
#+ARCHIVE: archive/%s_archive::
* DONE Old task
```

```sh
celorga archive --file work.org --pos 2 --apply
celorga archive --file work.org --pos 2 --archive-file archive/work.org_archive --apply
```

The first writes `work.org_archive` next to the file. The second fails when
`archive/` doesn't exist:
`Error: ENOENT: no such file or directory, open 'archive/work.org_archive'`.

Expected (`org-archive-location`): `#+ARCHIVE:` (and an inherited `ARCHIVE`
property) decides the target; `%s` is the file name, the path is relative to
the file, the part after `::` is an optional target heading. #434 mentioned
"configured archive destinations".

### AI suggestion

Resolve the target from the ARCHIVE property / keyword before falling back to
`<file>_archive`, and create missing parent directories (or report them clearly).

Environment: celorga 0.10.0 from npm, Linux.

(Diagnosis done with Claude Code.)

---

## C9 · aviaviavi/celorga

Title: agenda leaves out entries without a TODO keyword and plain active timestamps

```org
* Take out the bins
<2026-10-12 Mon +1w>
* Team call
<2026-10-13 Tue 10:00>
* Stretching
SCHEDULED: <2026-10-14 Wed +1d>
* TODO Errand
SCHEDULED: <2026-10-12 Mon>
```

```sh
celorga agenda --dir . --from 2026-10-12 --to 2026-10-15 --format json
```

Only "Errand" is listed. `--status all` doesn't change it, `--kind` accepts only
`scheduled|deadline`, and corpus nodes have no field for body timestamps.

Expected (Emacs agenda, also Bloom, formerly Grove): scheduled/deadline entries without a
keyword and active timestamps in the entry (including repeats) appear on their
days.

### AI suggestion

A `TIMESTAMP` item kind and keyword-less items in agenda output (or a flag to
include them), and active timestamps on corpus nodes.

Environment: celorga 0.10.0 from npm, Linux.

(Diagnosis done with Claude Code.)

---

## C2 · aviaviavi/celorga

Title: archive puts the :PROPERTIES: drawer before the planning line

```org
* Projects
** DONE Wrap up
CLOSED: <2026-09-30 Wed 10:00>
```

```sh
celorga archive --file work.org --pos 2 --apply
```

`work.org_archive` (0.10.0):

```org
** DONE Wrap up
:PROPERTIES:
:ARCHIVED_AT: 2026-10-31T13:38:31.111Z
:ARCHIVE_SOURCE: work.org
:ARCHIVE_SOURCE_LINE: 5
:ARCHIVE_PARENT_ID: parent-1
:ARCHIVE_HEADING_PATH: Projects/DONE Wrap up
:END:

CLOSED: <2026-09-30 Wed 10:00>
```

In Org syntax the planning line has to come directly after the heading, then the
property drawer. With the drawer (and a blank line) in between, Emacs no longer
sees `CLOSED` as planning; it becomes plain text. celorga itself still reads it,
so this only shows up in other tools.

### AI suggestion

Insert the archive drawer after the planning line and drop the blank line;
the LOGBOOK placement logic (`ensureLogbookDrawer`) already follows that rule.
Optional: Emacs' own names (`ARCHIVE_TIME`, `ARCHIVE_FILE`, `ARCHIVE_OLPATH`,
`ARCHIVE_CATEGORY`, `ARCHIVE_TODO`) would make archives readable by Emacs'
tooling too.

Environment: celorga 0.10.0 from npm, Linux.

(Diagnosis done with Claude Code.)

---

## C4 · aviaviavi/celorga

Title: No tag inheritance or #+FILETAGS; `query --tag` ignores the filter

```org
#+FILETAGS: :health:
* Sports :gym:
** TODO BJJ :bjj:
SCHEDULED: <2026-10-03 Sat>
*** TODO Guard passing
SCHEDULED: <2026-10-03 Sat>
```

- `agenda --format json`: BJJ has `["bjj"]`, Guard passing has `[]`.
- `compile corpus` has `inheritedProperties` (#435) but no inherited tags.
- `#+FILETAGS` is not used anywhere.
- `agenda --tag gym` (not in `--help`) returns nothing.
- `query --text Guard --tag nosuchtag` still returns "Guard passing": the tag
  filter seems to be ignored (separate bug).

Expected (Org default, `org-use-tag-inheritance` t): Guard passing's effective
tags are `health gym bjj`; the agenda shows them and tag filters use them.

### AI suggestion

Add `inheritedTags` / `effectiveTags` to corpus nodes and agenda items (FILETAGS,
then ancestors outermost first, then own), and make `--tag` filters match
effective tags. `org-tags-exclude-from-inheritance` could be a config list.

Environment: celorga 0.10.0 from npm, Linux.

(Diagnosis done with Claude Code.)

---

## C6 · aviaviavi/celorga

Title: Clock in/out commands (follow-up to #428)

#428 added clock reports and noted it "can start read-only/analysis-first before
editor integrations add start/stop clock commands". Editors can't add them on
their own without writing Org themselves, so this asks for the write side.

0.10.0: `celorga clock` and `query clocks` only report; an open clock
(`CLOCK: [2026-10-11 Sun 10:00]` with no end) is silently skipped by the report.

Expected (Org):

- clock in: `CLOCK: [2026-10-11 Sun 10:00]` at the top of the heading's
  `:LOGBOOK:` (created after planning and properties if missing); a clock
  running elsewhere is closed first, so only one runs at a time.
- clock out: the open line becomes
  `CLOCK: [2026-10-11 Sun 10:00]--[2026-10-11 Sun 10:45] =>  0:45`.
- cancel removes the open line; marking the task DONE closes it.

### AI suggestion

`clock in|out|cancel --file F --pos N [--now ISO] --apply` (`--now` is already
parsed elsewhere) plus `clock status` returning the running clock as JSON (file,
line, heading, start), and the report listing a running clock.

Environment: celorga 0.10.0 from npm, Linux.

(Diagnosis done with Claude Code.)

---

## G12 · yukaii/giallo.kak

Title: After a reload, changed lines stay uncolored

1. Open a file giallo highlights.
2. Change it outside Kakoune (another tool, git), then `:edit!`.
3. Do it again.

The first reload recolors fine. From the second on, the lines that changed stay
uncolored; moving the cursor doesn't help. `giallo-rehighlight` doesn't fix it;
`giallo-init-buffer` does. Measured with three runs of three reloads each:
re-init 9/9, rehighlight 3/9, nothing 3/9 (always only the first reload).

Likely cause: the per-buffer incremental state is not reset on an external
reload, so only changed lines are missing.

### AI suggestion

Reset the buffer's incremental state on `BufReload` (or do a full re-init there).

Environment: giallo.kak 0.4.0, Kakoune 2026.05.21.

(Diagnosis done with Claude Code.)

---

## G11 · yukaii/giallo.kak (a comment on [#12](https://github.com/yukaii/giallo.kak/issues/12), not a new issue)

#12 already reported both errors; this comment adds the root cause, a fix
checked in a clean Kakoune, and that it happens on Linux too.

Comment:

Same here on Linux (giallo.kak 0.4.0, Kakoune 2026.05.21): with giallo hooked
to `BufClose`, every buffer close logs the error to `*debug*`.

The `is not a number` part comes from clearing a `range-specs` option with an
empty string; the value needs a timestamp as its first element:

```kak
declare-option range-specs r
set-option buffer r ""                  # 'set-option':  is not a number
set-option buffer r %val{timestamp}     # works
```

So in `giallo-disable` this fixes both paths (checked in a clean Kakoune):

```kak
try %{ remove-highlighter buffer/giallo }
set-option buffer giallo_hl_ranges %val{timestamp}
```

One more thing that may belong here: the server keeps sending late responses
to a buffer that was just closed, e.g. `no such buffer '*celorga-capture*'`
for a scratch buffer closed right after use.

(Diagnosis done with Claude Code.)

---
