#!/bin/sh
# celorga-insert-note.sh FILE LINE NOTE_FILE [TITLE]
#
# Adds the text in NOTE_FILE to the :LOGBOOK: drawer of the heading at LINE
# of FILE, in the Emacs note format:
#   - CLOSING NOTE <2026-10-01 Thu 10:00> \\
#     the note text
# TITLE comes from Emacs org-log-note-headings: "CLOSING NOTE" for DONE,
# "Note taken on" by default. celorga has no command for a free note
# (--logbook writes only the "State X from Y" line).
#
# The layout is that of the celorga LOGBOOK itself (todo.ts
# ensureLogbookDrawer): a drawer of its own after the planning lines and
# :PROPERTIES:. The search stays in the OWN body of the heading (it ends at
# the first subheading); otherwise the note of a parent landed in the
# drawer of its child. The stamp has the format of the celorga "State"
# lines: active <...>, English day name.
# An empty note leaves the file untouched. No newline is added to a last
# line without one. Errors in CELORGA_LANG (celorga-lang.sh).
set -eu

file=$1
line=$2
note=$3
heading=${4:-Note taken on}
here=$(dirname "$0")
. "$here/celorga-lang.sh"
[ -f "$file" ] || die err_no_file "$file"
stamp=$(LC_TIME=C date '+<%Y-%m-%d %a %H:%M>')

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

awk -v n="$line" -v note="$note" -v head="$heading" -v stamp="$stamp" '
function drawer(name, from, to,    i) {     # :NAME: ... :END: -> the :END: line, else 0
    for (i = from; i < to; i++)
        if (L[i] ~ "^[ \t]*:" name ":[ \t]*$") {
            for (; i < to; i++) if (L[i] ~ /^[ \t]*:END:[ \t]*$/) return i
            return 0
        }
    return 0
}
{ L[NR] = $0 }
END {
    while ((getline t < note) > 0) N[++nn] = t
    while (nn > 0 && N[nn] ~ /^[ \t]*$/) nn--
    if (nn == 0) exit 3
    if (L[n] !~ /^\*+[ \t]/) exit 4                  # not a heading
    for (end = n + 1; end <= NR && L[end] !~ /^\*+[ \t]/; end++) ;
    at = n + 1
    while (at < end && L[at] ~ /^[ \t]*(SCHEDULED|DEADLINE|CLOSED):/) at++
    if ((p = drawer("PROPERTIES", at, end))) at = p + 1
    lb = drawer("LOGBOOK", at, end)
    entry = "- " head " " stamp " \\\\"
    for (i = 1; i <= nn; i++) entry = entry "\n  " N[i]
    if (!lb) entry = ":LOGBOOK:\n" entry "\n:END:"
    for (i = 1; i <= NR; i++) {
        if (i == (lb ? lb : at)) print entry
        print L[i]
    }
    if (!lb && at > NR) print entry
}' "$file" > "$tmp" && rc=0 || rc=$?

case $rc in
    0)
        [ -z "$(tail -c1 "$file")" ] || { printf '%s' "$(cat "$tmp")" > "$tmp.x"; mv "$tmp.x" "$tmp"; }
        cat "$tmp" > "$file"
        ;;
    3) ;;
    4) die err_not_heading "$line" ;;
    *) exit "$rc" ;;
esac
