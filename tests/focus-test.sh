#!/bin/sh
# celorga-focus.sh: the focus screen (Focus HUD), against tests/golden. Needs the celorga CLI.
# Today 2026-10-09, time 14:22, width 70.
. "$(dirname "$0")/lib.sh"
S=$PLUGIN/celorga-focus.sh
F=$FIX/focus.org
export CELORGA_TODAY=2026-10-09 CELORGA_NOW=14:22

# focus NAME GOLDEN LINE [TITLE]
focus() {
    rm -f "$TMP/out"
    got=$("$S" "$F" "$3" 70 "$TMP/out" "${4:-}" 2>&1) && rc=0 || rc=$?
    eq "$1: exit status" 0 "$rc"
    got=$(printf '%s\n--- text\n' "$got"; cat "$TMP/out" 2>/dev/null)
    golden "$1" "$2" "$got"
    # frame lines must be exactly as wide as the screen (alignment)
    bad=$(grep '^[╭│╰┌└]' "$TMP/out" | awk '{ if (length($0) != 70) print NR ": " length($0) }')
    eq "$1: frame width" "" "$bad"
}

focus "full task"                  focus-full.txt 2
focus "late plan"                  focus-late.txt 25
focus "no effort, clocked time"    focus-clocked.txt 28
focus "done, past deadline"        focus-done.txt 32
focus "empty heading"              focus-empty.txt 34
focus "subtask, parent task"       focus-subtask.txt 23
focus "repeating task"             focus-repeat.txt 35
CELORGA_LANG=tr \
focus "full task in Turkish"       focus-full-tr.txt 2

# When the line moved, the heading is found by its title; else an error
got=$("$S" "$F" 3 70 "$TMP/out" "Late task" | sed -n 's/^set-option global celorga_focus_line //p')
eq "found again by title" 25 "$got"
eq "task not found" "task not found" "$("$S" "$F" 3 70 "$TMP/out" "no such task" 2>&1)"
eq "task not found: tr" "görev bulunamadı" "$(CELORGA_LANG=tr "$S" "$F" 3 70 "$TMP/out" "no such task" 2>&1)"

finish
