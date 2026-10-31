#!/bin/sh
# celorga-structure.sh OP LINE INPUT OUT
#
# Editing the heading structure (Emacs org-promote/demote/move-subtree,
# Doom +org/insert-item-below). celorga has no commands for these, so they
# are text operations here.
#
#   OP:     promote | demote | up | down | insert
#   LINE:   the cursor line (from 1)
#   INPUT:  the buffer contents (a file), OUT: the new contents (a file)
#   stdout: "LINE COLUMN" -- where the cursor goes after the operation
#   error:  exit 2, a short message on stderr (CELORGA_LANG); OUT untouched
#
# Input and output are files so that it can be tested without Kakoune
# (tests/structure-test.sh).
#
# Behavior (as in Emacs):
#   promote/demote  ALL headings in the subtree go one level up/down;
#                   level 1 cannot be promoted further
#   up/down         the subtree swaps places with the neighbouring sibling
#                   of the same level; the parent boundary is not crossed
#   insert          on a list item: a new item with the same indent after
#                   the item (and its lines), with "[ ]" when it has a
#                   checkbox; on a heading: a new heading of the same level
#                   after the subtree (org-insert-heading-respect-content);
#                   "TODO" when the heading has a TODO keyword (the Doom
#                   behavior). The cursor ends at the end of the new line.
set -eu

op="$1"
cur="$2"
in="$3"
out="$4"
here=$(dirname "$0")
. "$here/celorga-lang.sh"
err=$(mktemp)
trap 'rm -f "$err"' EXIT

awk -v op="$op" -v cur="$cur" -v out="$out" '
function lvl(s) { return match(s, /^\*+[ \t]/) ? RLENGTH - 1 : 0 }
function die(key, arg) { print key "\t" arg > "/dev/stderr"; exit 2 }   # the shell prints the text
function subend(h,    j, L) { L = lvl(T[h]); for (j = h + 1; j <= n; j++) if (lvl(T[j]) && lvl(T[j]) <= L) return j; return n + 1 }
function emit(i) { for (i = 1; i <= n; i++) print R[i] > out; close(out) }
{ T[++n] = $0 }
END {
    # the cursor line or the nearest heading above it
    h = 0
    for (i = cur; i >= 1; i--) if (lvl(T[i])) { h = i; break }

    if (op == "insert") {
        line = T[cur]
        if (match(line, /^[ \t]*([-+]|[0-9]+[.)])[ \t]+/) || match(line, /^[ \t]+\*[ \t]+/)) {
            # a list item: indent + bullet
            ind = line; sub(/[^ \t].*$/, "", ind)
            rest = substr(line, length(ind) + 1)
            bullet = rest; sub(/[ \t].*$/, "", bullet)
            if (bullet ~ /^[0-9]+[.)]$/) {
                num = bullet; sub(/[.)]$/, "", num); sep = substr(bullet, length(bullet))
                bullet = (num + 1) sep
            }
            box = (rest ~ /^[^ \t]+[ \t]+\[[ xX-]\]/) ? " [ ]" : ""
            # the end of the item: lines indented deeper (and blank lines between)
            e = cur + 1
            while (e <= n) {
                t = T[e]; ti = t; sub(/[^ \t].*$/, "", ti)
                if (t ~ /^[ \t]*$/) { e++; continue }
                if (length(ti) > length(ind) && !lvl(t)) { e++; continue }
                break
            }
            while (e - 1 > cur && T[e - 1] ~ /^[ \t]*$/) e--
            new = ind bullet box " "
        } else {
            if (h) {
                L = lvl(T[h])
                e = subend(h)
                while (e - 1 > h && T[e - 1] ~ /^[ \t]*$/) e--
                kw = (T[h] ~ /^\*+[ \t]+(TODO|IN_PROGRESS|DONE|CANCELED|CANCELLED)([ \t]|$)/) ? "TODO " : ""
                new = substr("**********************************", 1, L) " " kw
            } else {
                e = cur + 1
                new = "* "
            }
        }
        k = 0
        for (i = 1; i < e; i++) R[++k] = T[i]
        R[++k] = new; nl = k
        for (i = e; i <= n; i++) R[++k] = T[i]
        n = k; emit()
        print nl, length(new) + 1
        exit 0
    }

    if (!h) die("st_no_heading")
    L = lvl(T[h]); e = subend(h)

    if (op == "promote" || op == "demote") {
        if (op == "promote" && L == 1) die("st_top_level")
        for (i = 1; i <= n; i++) R[i] = T[i]
        for (i = h; i < e; i++) if (lvl(T[i])) R[i] = (op == "demote") ? "*" T[i] : substr(T[i], 2)
        emit()
        # the cursor stays on its line; on a heading line the column moves
        # by one, staying at the line start is enough
        print cur, 1
        exit 0
    }

    if (op == "up") {
        p = 0
        # Deeper headings are children of the previous sibling: skip them.
        # A shallower heading is the parent: stop there.
        for (i = h - 1; i >= 1; i--) {
            if (!lvl(T[i]) || lvl(T[i]) > L) continue
            if (lvl(T[i]) == L) p = i
            break
        }
        if (!p) die("st_no_sibling_up")
        k = 0
        for (i = 1; i < p; i++) R[++k] = T[i]
        for (i = h; i < e; i++) R[++k] = T[i]
        for (i = p; i < h; i++) R[++k] = T[i]
        for (i = e; i <= n; i++) R[++k] = T[i]
        emit()
        print p + (cur - h), 1
        exit 0
    }

    if (op == "down") {
        if (e > n || lvl(T[e]) != L) die("st_no_sibling_down")
        e2 = subend(e)
        k = 0
        for (i = 1; i < h; i++) R[++k] = T[i]
        for (i = e; i < e2; i++) R[++k] = T[i]
        for (i = h; i < e; i++) R[++k] = T[i]
        for (i = e2; i <= n; i++) R[++k] = T[i]
        emit()
        print h + (e2 - e) + (cur - h), 1
        exit 0
    }

    die("st_unknown_op", op)
}' "$in" 2> "$err" && exit 0 || rc=$?
[ "$rc" = 2 ] && IFS=$(printf '\t') read -r k a < "$err" || { cat "$err" >&2; exit "$rc"; }
t "$k" "$a" >&2
echo >&2
exit 2
