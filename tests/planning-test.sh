#!/bin/sh
# celorga-fix-planning.sh: "X:<" -> "X: <" only in the planning lines of the
# target heading; nothing else may change.
. "$(dirname "$0")/lib.sh"
S=$PLUGIN/celorga-fix-planning.sh

fix() {
    printf '%b' "$2" > "$TMP/a.org"
    "$S" "$TMP/a.org" "$3"
    eq "$1" "$(printf '%b' "$4")" "$(cat "$TMP/a.org")"
}

fix "from the body, one line"    '* TODO A\nSCHEDULED:<2026-09-24 Thu>\nbody\n' 3 '* TODO A\nSCHEDULED: <2026-09-24 Thu>\nbody'
fix "two on one line"            '* DONE A\nCLOSED:<2026-09-25 Fri 19:01> SCHEDULED:<2026-09-24 Thu>\n' 1 '* DONE A\nCLOSED: <2026-09-25 Fri 19:01> SCHEDULED: <2026-09-24 Thu>'
fix "two planning lines"         '* DONE A\nCLOSED:<2026-09-25 Fri>\nDEADLINE:<2026-09-24 Thu>\n' 1 '* DONE A\nCLOSED: <2026-09-25 Fri>\nDEADLINE: <2026-09-24 Thu>'
fix "already right"              '* TODO A\nSCHEDULED: <2026-09-24 Thu>\n' 1 '* TODO A\nSCHEDULED: <2026-09-24 Thu>'
fix "body text untouched"        '* TODO A\nbody SCHEDULED:<2026-09-24 Thu> text\n' 1 '* TODO A\nbody SCHEDULED:<2026-09-24 Thu> text'
fix "other heading untouched"    '* TODO A\n* TODO B\nSCHEDULED:<2026-09-24 Thu>\n' 1 '* TODO A\n* TODO B\nSCHEDULED:<2026-09-24 Thu>'
fix "no heading"                 'preface\n' 1 'preface'

# closed: a CLOSED on the line of SCHEDULED/DEADLINE moves to its own line (end of the planning)
closed() {
    printf '%b' "$2" > "$TMP/a.org"
    "$S" "$TMP/a.org" 1 closed
    eq "$1" "$(printf '%b' "$3")" "$(cat "$TMP/a.org")"
}
C='CLOSED: [2026-10-10 Sat 10:00]'
P='SCHEDULED: <2026-10-11 Sun>'
D='DEADLINE: <2026-10-20 Tue>'
closed "closed: first (Emacs)"   "* DONE A\n$C $P\nbody\n"     "* DONE A\n$P\n$C\nbody"
closed "closed: last"            "* DONE A\n$P $C\n"           "* DONE A\n$P\n$C"
closed "closed: in the middle"   "* DONE A\n$D $C $P\n"        "* DONE A\n$D $P\n$C"
closed "closed: two lines"       "* DONE A\n$C $P\n$D\nbody\n" "* DONE A\n$P\n$D\n$C\nbody"
closed "closed: alone"           "* DONE A\n$C\n$P\n"          "* DONE A\n$C\n$P"
closed "closed: indent"          "** DONE A\n   $C $P\n"       "** DONE A\n   $P\n   $C"
closed "closed: without spaces"  "* DONE A\nCLOSED:<2026-10-10 Sat> SCHEDULED:<2026-10-11 Sun>\n" \
                                 "* DONE A\nSCHEDULED: <2026-10-11 Sun>\nCLOSED: <2026-10-10 Sat>"
fix "no split without closed"    "* DONE A\n$C $P\n" 1 "* DONE A\n$C $P"

# with celorga: a reopened task keeps its date, CLOSED goes
printf '* DONE A\n%s %s\nbody\n' "$C" "$P" > "$TMP/a.org"
"$S" "$TMP/a.org" 1 closed
celorga todo set --status todo --file "$TMP/a.org" --pos 1 --apply > /dev/null 2>&1
eq "reopening with celorga" "$(printf '* TODO A\n%s\nbody' "$P")" "$(cat "$TMP/a.org")"
# Reminder: once celorga fixes it, the closed step can go (docs/celorga-issues.md: C5)
printf '* DONE A\n%s %s\n' "$C" "$P" > "$TMP/a.org"
celorga todo set --status todo --file "$TMP/a.org" --pos 1 --apply > /dev/null 2>&1
if [ "$(cat "$TMP/a.org")" = "$(printf '* TODO A\n%s' "$P")" ]; then
    echo "NOTE: celorga no longer drops the date on the line of CLOSED -- the closed step of fix-planning can go"
fi

# merge: a task without a repeater, once done, gets one planning line (Grove format, CLOSED inactive)
merge() {
    printf '%b' "$2" > "$TMP/a.org"
    "$S" "$TMP/a.org" 1 merge
    eq "$1" "$(printf '%b' "$3")" "$(cat "$TMP/a.org")"
}
K='CLOSED: <2026-10-11 Sun 17:00>'
KP='CLOSED: [2026-10-11 Sun 17:00]'
P2='SCHEDULED: <2026-10-11 Sun>'
merge "merge: the separate line of celorga" "* DONE A\n$P2\n$K\nbody\n" "* DONE A\n$P2 $KP\nbody"
merge "merge: CLOSED on top"           "* DONE A\n$K\n$P2\n"         "* DONE A\n$P2 $KP"
merge "merge: order S D C"             "* DONE A\n$D $P2\n$K\n"      "* DONE A\n$P2 $D $KP"
merge "merge: CLOSED only"             "* DONE A\n$K\n"               "* DONE A\n$KP"
merge "merge: indent"                  "** DONE A\n   $P2\n   $K\n"  "** DONE A\n   $P2 $KP"
merge "merge: no planning, untouched"  "* DONE A\nbody\n"            "* DONE A\nbody"
printf '* DONE A\n%s %s\n' "$P2" "$KP" > "$TMP/b.org"; touch -d '2020-01-01' "$TMP/b.org"; "$S" "$TMP/b.org" 1 merge
eq "merge: no write when already in Grove format" "2020-01-01" "$(date -r "$TMP/b.org" +%F)"

# round trip with celorga: done + merge, then closed + reopen
printf '* TODO A\n%s\nbody\n' "$P2" > "$TMP/a.org"
celorga todo set --status done --file "$TMP/a.org" --pos 1 --apply > /dev/null 2>&1
"$S" "$TMP/a.org" 1 merge
eq "with celorga: DONE on one line" "SCHEDULED: <2026-10-11 Sun> CLOSED: [" "$(sed -n 2p "$TMP/a.org" | cut -c1-37)"
"$S" "$TMP/a.org" 1 closed
celorga todo set --status todo --file "$TMP/a.org" --pos 1 --apply > /dev/null 2>&1
eq "with celorga: reopening drops CLOSED" "$(printf '* TODO A\n%s\nbody' "$P2")" "$(cat "$TMP/a.org")"

printf '* TODO A\nSCHEDULED:<2026-09-24 Thu>' > "$TMP/a.org"; "$S" "$TMP/a.org" 1
eq "no newline added at the end" "Thu>" "$(tail -c4 "$TMP/a.org")"

# Without changes the file is not written again (same mtime)
printf '* TODO A\n' > "$TMP/b.org"; touch -d '2020-01-01' "$TMP/b.org"; "$S" "$TMP/b.org" 1
eq "no write without changes" "2020-01-01" "$(date -r "$TMP/b.org" +%F)"

finish
