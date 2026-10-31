#!/bin/sh
# celorga-agenda.sh: weekly agenda and TODO list, against tests/golden.
# Needs the celorga CLI. Today = 2026-10-01, width 70.
. "$(dirname "$0")/lib.sh"
S=$PLUGIN/celorga-agenda.sh
O=$TMP/out.txt

# screen NAME GOLDEN ARGS...: commands + text, paths reduced to FIX; the
# script must succeed (an error message is no golden result)
screen() {
    name=$1 golden=$2
    shift 2
    rm -f "$O"
    got=$("$S" "$@" 2>&1) && rc=0 || rc=$?
    eq "$name: exit status" 0 "$rc"
    got=$(printf '%s\n--- text\n' "$got"; cat "$O" 2>/dev/null)
    golden "$name" "$golden" "$(printf '%s\n' "$got" | sed "s|$FIX/org|FIX|g; s|$FIX/progress|FIX|g; s|$FIX/repeat|FIX|g; s|$FIX/warning|FIX|g")"
}

screen "week"                   agenda-week.txt        week "$FIX/org" "$O" 70 "" 2026-10-01 7
screen "week, tag filter"       agenda-week-tag.txt    week "$FIX/org" "$O" 70 home 2026-10-01 7
CELORGA_TODAY=2026-10-03 \
screen "today mid-week"         agenda-midweek.txt     week "$FIX/org" "$O" 70 "" 2026-10-01 7
screen "today not in range"     agenda-no-today.txt    week "$FIX/org" "$O" 70 "" 2026-10-08 3
screen "month and year change"  agenda-new-year.txt    week "$FIX/org" "$O" 70 "" 2026-12-29 7
screen "todo list"              todo.txt               todo "$FIX/org" "$O" 70 ""
screen "todo list, filter"      todo-tag.txt           todo "$FIX/org" "$O" 70 work
screen "progress lines"         agenda-progress.txt    week "$FIX/progress" "$O" 70 "" 2026-10-01 2
# Repeating tasks as in Emacs: on past days only the base day, today once
# "Nd late" (from the base), in the future every repeat; for a deadline only
# the nearest "in Nd"
screen "repeating tasks"        agenda-repeat.txt      week "$FIX/repeat" "$O" 70 "" 2026-09-28 7
# Upcoming deadlines from the celorga warning (0.9.1+): also outside the 3
# visible days (in 10d); one with -2d only in its last 2 days, none further
# than 14 days or finished; a repeating deadline with a past base only
# "overdue" (no warning for its next repeat)
screen "upcoming deadlines"     agenda-warning.txt     week "$FIX/warning" "$O" 70 "" 2026-10-01 3
CELORGA_LANG=tr \
screen "week in Turkish"        agenda-week-tr.txt     week "$FIX/org" "$O" 70 "" 2026-10-01 7

# Frame lines exactly as wide as the screen (alignment)
"$S" week "$FIX/org" "$O" 70 home 2026-10-01 7 >/dev/null
eq "frame width" "" "$(awk '/^[╭│╰]/ && length($0) != 70 { print NR ": " length($0) }' "$O")"
CELORGA_LANG=tr "$S" week "$FIX/org" "$O" 70 home 2026-10-01 7 >/dev/null
eq "frame width: tr" "" "$(awk '/^[╭│╰]/ && length($0) != 70 { print NR ": " length($0) }' "$O")"

# A trailing "/" or a relative directory: the same output (tag inheritance too)
a=$("$S" todo "$FIX/org" "$O" 70 ""; cat "$O")
b=$("$S" todo "$FIX/org/" "$O" 70 ""; cat "$O")
c=$(cd "$FIX" && "$S" todo org "$O" 70 ""; cat "$O")
eq "directory with a trailing /" "$a" "$b"
eq "relative directory" "$a" "$c"

finish
