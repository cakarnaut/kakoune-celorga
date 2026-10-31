#!/bin/sh
# celorga-outline.sh INPUT CURSOR DEPTH CLOSED OUT
#
# Instead of folding, which Kakoune does not have: the list of headings of
# an org buffer (Emacs org-goto / Doom SPC m .).
#
#   INPUT   the buffer contents (a file). NOT the file on disk: unsaved
#           changes show too and line numbers match the buffer.
#           (celorga compile reads the disk, so it is not used.)
#   CURSOR  the cursor line in the source buffer
#   DEPTH   deeper headings are hidden (0 = no limit)
#   CLOSED  source line numbers, separated by spaces: the subheadings of
#           these headings are hidden (like folding with TAB in Emacs)
#   OUT     the list text
#
# List lines are the headings THEMSELVES (with their stars), so giallo can
# color them as org. Headings with hidden subheadings end in " …".
#
# stdout: kakoune commands
#   celorga_outline_targets  the source line number for every list line
#   celorga_outline_line     the line of the heading the cursor is in
set -eu

here=$(dirname "$0")
. "$here/celorga-lang.sh"

in="$1"
cur="$2"
depth="$3"
closed="$4"
out="$5"

awk -v cur="$cur" -v depth="$depth" -v closed="$closed" -v out="$out" -v none="$(t ol_none)" '
function lvl(s) { return match(s, /^\*+[ \t]/) ? RLENGTH - 1 : 0 }
BEGIN { nc = split(closed, c, " "); for (i = 1; i <= nc; i++) isclosed[c[i]] = 1 }
{ L = lvl($0); if (L) { n++; H[n] = $0; S[n] = NR; V[n] = L } }
END {
    hide_below = 0   # deeper than this level is hidden (a closed ancestor)
    sel = 0
    for (i = 1; i <= n; i++) {
        L = V[i]
        if (hide_below && L > hide_below) continue
        hide_below = 0
        if (depth > 0 && L > depth) continue
        # the heading the cursor is in: the last heading before the cursor
        # (when hidden, its nearest visible ancestor is picked)
        line = H[i]
        has_kids = (i < n && V[i + 1] > L)
        hidden = has_kids && (S[i] in isclosed || (depth > 0 && L == depth))
        if (hidden) line = line " …"
        m++
        print line > out
        targets = targets " " S[i]
        if (S[i] <= cur) sel = m
        if (S[i] in isclosed) hide_below = L
    }
    if (m == 0) print none > out
    close(out)
    print "set-option buffer celorga_outline_targets" targets
    print "set-option buffer celorga_outline_line " (sel ? sel : 1)
}' "$in"
