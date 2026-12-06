#!/bin/sh
# celorga-fix-planning.sh FILE LINE [closed|merge]
#
# WORKAROUND (docs/celorga-issues.md: C3, C5): remove when celorga fixes them.
# In the planning lines of the heading at or above LINE:
#   - turns "SCHEDULED:<" / "DEADLINE:<" / "CLOSED:<" without a space into
#     "X: <". The celorga reader knows the spaceless form, its writers do
#     not: plan set keeps the old date and adds the new one, todo puts
#     CLOSED on a line of its own.
#   - closed: moves a CLOSED that shares a line with SCHEDULED/DEADLINE to
#     its own line at the end of the planning. When a task is reopened,
#     celorga removes the WHOLE line holding CLOSED (on the Emacs line
#     "CLOSED: [..] SCHEDULED: <..>" the date goes too); when CLOSED does
#     not start the line, it removes nothing. A CLOSED on its own line is
#     removed correctly (0.9.0, measured).
#   - merge (when a task without a repeater is done): joins the planning
#     lines into one, the way the Grove phone app writes it:
#     "SCHEDULED: <..> DEADLINE: <..> CLOSED: [..]" (CLOSED inactive).
#     celorga writes CLOSED on a line of its own, active; Grove and Emacs
#     take only the ONE line under the heading as planning -- with the
#     second line in the body, the LOGBOOK after it is no drawer either and
#     its active stamps show up as events in the Grove agenda.
# Touches nothing else; does not write the file when nothing changes.
set -eu

file=$1
line=$2
mode=${3:-}
[ -f "$file" ] || exit 0

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

awk -v n="$line" -v mode="$mode" '
{ L[NR] = $0 }
NR <= n && /^\*+[ \t]/ { h = NR }
END {
    for (i = h + 1; h && i <= NR && L[i] ~ /^[ \t]*(SCHEDULED|DEADLINE|CLOSED):/; i++) {
        c += gsub(/SCHEDULED:</, "SCHEDULED: <", L[i]) + gsub(/DEADLINE:</, "DEADLINE: <", L[i]) \
           + gsub(/CLOSED:</, "CLOSED: <", L[i])
        if (mode == "closed" && L[i] ~ /(SCHEDULED|DEADLINE):/ &&
            match(L[i], /CLOSED:[ \t]*[[<][^]>]*[]>]/)) {
            ind = L[i]; sub(/[^ \t].*$/, "", ind)
            moved = ind substr(L[i], RSTART, RLENGTH)
            rest = substr(L[i], 1, RSTART - 1) " " substr(L[i], RSTART + RLENGTH)
            gsub(/[ \t]+/, " ", rest); sub(/^ /, "", rest); sub(/ $/, "", rest)
            L[i] = ind rest
            c++
        }
    }
    if (mode == "merge" && h && i > h + 1) {
        ind = L[h + 1]; sub(/[^ \t].*$/, "", ind); P["S"] = P["D"] = P["C"] = ""
        for (j = h + 1; j < i; j++)
            for (s = L[j]; match(s, /(SCHEDULED|DEADLINE|CLOSED):[ \t]*[[<][^]>]*[]>]/); s = substr(s, RSTART + RLENGTH)) {
                t = substr(s, RSTART, RLENGTH); k = substr(t, 1, 1)
                if (k == "C") { sub(/[[<]/, "[", t); sub(/[]>]$/, "]", t) }  # CLOSED inactive
                P[k] = P[k] (P[k] != "" ? " " : "") t
            }
        new = P["S"]
        if (P["D"] != "") new = new (new != "" ? " " : "") P["D"]
        if (P["C"] != "") new = new (new != "" ? " " : "") P["C"]
        if (i > h + 2 || L[h + 1] != ind new) {
            L[h + 1] = ind new; c++
            for (j = h + 2; j < i; j++) L[j] = "\001"
        }
    }
    for (j = 1; j <= NR; j++) {
        if (L[j] != "\001") print L[j]
        if (moved != "" && j == i - 1) print moved
    }
    exit c ? 0 : 3
}' "$file" > "$tmp" && rc=0 || rc=$?

case $rc in
    0)
        [ -z "$(tail -c1 "$file")" ] || { printf '%s' "$(cat "$tmp")" > "$tmp.x"; mv "$tmp.x" "$tmp"; }
        cat "$tmp" > "$file"
        ;;
    3) ;;
    *) exit "$rc" ;;
esac
