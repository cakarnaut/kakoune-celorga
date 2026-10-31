#!/bin/sh
# celorga-insert-note.sh: the note goes to the right place in the own :LOGBOOK: of the heading.
. "$(dirname "$0")/lib.sh"
S=$PLUGIN/celorga-insert-note.sh

# note NAME FILE_CONTENT LINE NOTE EXPECTED
# The time stamp varies, so what is inside <...> becomes "TIME".
note() {
    printf '%b' "$2" > "$TMP/a.org"
    printf '%b' "$4" > "$TMP/note.txt"
    "$S" "$TMP/a.org" "$3" "$TMP/note.txt" 'CLOSING NOTE' 2>/dev/null || echo "(error)" >> "$TMP/a.org"
    eq "$1" "$(printf '%b' "$5")" "$(sed 's/NOTE <[^>]*>/NOTE <TIME>/' "$TMP/a.org")"
}

note "no drawer" \
    '* DONE A\nbody\n' 1 'done\n' \
    '* DONE A\n:LOGBOOK:\n- CLOSING NOTE <TIME> \\\\\n  done\n:END:\nbody'
note "after the planning lines" \
    '* DONE A\nSCHEDULED: <2026-10-01 Thu>\nCLOSED: <2026-10-01 Thu 10:00>\nbody\n' 1 'x\n' \
    '* DONE A\nSCHEDULED: <2026-10-01 Thu>\nCLOSED: <2026-10-01 Thu 10:00>\n:LOGBOOK:\n- CLOSING NOTE <TIME> \\\\\n  x\n:END:\nbody'
note "after PROPERTIES, not inside" \
    '* DONE A\n:PROPERTIES:\n:ID: 1\n:END:\nbody\n' 1 'x\n' \
    '* DONE A\n:PROPERTIES:\n:ID: 1\n:END:\n:LOGBOOK:\n- CLOSING NOTE <TIME> \\\\\n  x\n:END:\nbody'
note "at the end of an existing LOGBOOK" \
    '* DONE A\n:LOGBOOK:\n- State "DONE" from "TODO" <2026-10-01 Thu 10:00>\n:END:\n' 1 'x\n' \
    '* DONE A\n:LOGBOOK:\n- State "DONE" from "TODO" <2026-10-01 Thu 10:00>\n- CLOSING NOTE <TIME> \\\\\n  x\n:END:'
note "the note of a parent stays out of the drawer of its child" \
    '* DONE A\nbody\n** B\n:LOGBOOK:\n- old\n:END:\n' 1 'x\n' \
    '* DONE A\n:LOGBOOK:\n- CLOSING NOTE <TIME> \\\\\n  x\n:END:\nbody\n** B\n:LOGBOOK:\n- old\n:END:'
note "note of several lines, trailing blank lines go" \
    '* DONE A\n' 1 'one\ntwo\n\n\n' \
    '* DONE A\n:LOGBOOK:\n- CLOSING NOTE <TIME> \\\\\n  one\n  two\n:END:'
note "empty note: the file is untouched" \
    '* DONE A\nbody\n' 1 '\n\n' \
    '* DONE A\nbody'
note "a line that is no heading: error, the file stays" \
    '* DONE A\nbody\n' 2 'x\n' \
    '* DONE A\nbody\n(error)'

# Without a newline at the end, it stays that way
printf '* DONE A' > "$TMP/a.org"; printf 'x\n' > "$TMP/note.txt"
"$S" "$TMP/a.org" 1 "$TMP/note.txt" 'CLOSING NOTE'
eq "no newline added at the end" ":END:" "$(tail -c5 "$TMP/a.org")"

# Errors in the language of CELORGA_LANG
printf '* DONE A\nbody\n' > "$TMP/a.org"
eq "not a heading: en" "line 2 is not a heading" "$("$S" "$TMP/a.org" 2 "$TMP/note.txt" 2>&1)"
eq "not a heading: tr" "satır 2 bir başlık değil" "$(CELORGA_LANG=tr "$S" "$TMP/a.org" 2 "$TMP/note.txt" 2>&1)"

finish
