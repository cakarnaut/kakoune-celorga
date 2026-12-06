#!/bin/sh
# celorga-repeat.sh done FILE LINE OLD_STATE NEW_STATE
# celorga-repeat.sh event FILE LINE
# celorga-repeat.sh extras FILE LINE KIND
# celorga-repeat.sh restore FILE LINE KIND EXTRAS
#
# WORKAROUND (docs/celorga-issues.md: C1, C7): celorga does not advance a
# repeating task when it is done; plan set also drops the time, repeater
# and warning delay of the stamp.
#
# The rules are those of the Grove phone app (rrajath/grove:
# OrgMutations.markDone, OrgTimestamp.advanceRepeater) -- whichever device
# finishes the task, the file ends up the same. Two differences from Emacs:
# months and years stick to the month end (Jan 31 +1m -> Feb 28; Emacs:
# Mar 3), ++ ignores the time for day units.
#   +1d  once forward          ++1d  to the first repeat after today
#   .+1d forward from today    units: h d w m y (h without a time: same day)
#   Time, time range, warning (-3d) and habit (/3d) are kept.
#
# done: when the heading at LINE went to a finished state (DONE, CANCELED)
#   and SCHEDULED / DEADLINE repeat: the repeating stamps advance, the
#   heading goes back to OLD_STATE (Grove keeps the keyword; TODO when
#   OLD_STATE is empty or finished), CLOSED goes away, the TOP of :LOGBOOK:
#   gets 'State "DONE"       from "TODO"       [..]', :PROPERTIES: gets
#   :LAST_REPEAT: [..] (inactive stamps). Prints the new planning lines.
#   Without a repeater: exit 3, the file is not touched.
# event: a heading without a keyword (an "event" in Grove): the repeaters
#   in SCHEDULED / DEADLINE and on the separate stamp line (right below the
#   planning, or the first line after the drawers, made of active stamps
#   only) advance; heading, LOGBOOK and LAST_REPEAT stay untouched.
# extras: what follows the day name in the KIND (scheduled|deadline) stamp
#   (" 07:30 +1d -3d"); empty without a stamp or extras.
# restore: puts EXTRAS back into the KIND stamp when it has none (plan set
#   drops them).
# Errors in CELORGA_LANG (celorga-lang.sh). CELORGA_TODAY / CELORGA_NOW: for the tests.
set -eu

cmd=$1
file=$2
line=$3
here=$(dirname "$0")
. "$here/celorga-lang.sh"
[ -f "$file" ] || die err_no_file "$file"
today=${CELORGA_TODAY:-$(date +%F)}
now=${CELORGA_NOW:-$(date +%H:%M)}

tmp=$(mktemp)
trap 'rm -f "$tmp" "$tmp.msg"' EXIT

awk -v cmd="$cmd" -v n="$line" -v a1="${4:-}" -v a2="${5:-}" -v today="$today" -v now="$now" \
    -v msg="$tmp.msg" '
function jdn(y, m, d,    a) {
    a = int((14 - m) / 12); y = y + 4800 - a; m = m + 12 * a - 3
    return d + int((153 * m + 2) / 5) + 365 * y + int(y / 4) - int(y / 100) + int(y / 400) - 32045
}
function ymd(j,    a, b, c, d, e, m) {               # day number -> YYYY-MM-DD
    a = j + 32044; b = int((4 * a + 3) / 146097); c = a - int(146097 * b / 4)
    d = int((4 * c + 3) / 1461); e = c - int(1461 * d / 4); m = int((5 * e + 2) / 153)
    return sprintf("%04d-%02d-%02d", 100 * b + d - 4800 + int(m / 10), m + 3 - 12 * int(m / 10),
                   e - int((153 * m + 2) / 5) + 1)
}
function dow(j) { return substr("MonTueWedThuFriSatSun", (j % 7) * 3 + 1, 3) }
function dj(s) { return jdn(substr(s, 1, 4) + 0, substr(s, 6, 2) + 0, substr(s, 9, 2) + 0) }
function addm(j, k,    s, t, y, m, d, last) {         # add k months; the day sticks to the month end
    s = ymd(j); t = substr(s, 1, 4) * 12 + substr(s, 6, 2) - 1 + k
    y = int(t / 12); m = t % 12 + 1; d = substr(s, 9, 2) + 0
    last = jdn(y + (m == 12), m % 12 + 1, 1) - jdn(y, m, 1)
    return jdn(y, m, d > last ? last : d)
}
function mins(t) { return substr(t, 1, index(t, ":") - 1) * 60 + substr(t, index(t, ":") + 1) }
function hhmm(m) { return sprintf("%02d:%02d", int(m / 60), m % 60) }
function step(k, u) {                                 # J day, T minutes (-1 without a time)
    if (u == "d") J += k
    else if (u == "w") J += 7 * k
    else if (u == "m") J = addm(J, k)
    else if (u == "y") J = addm(J, 12 * k)
    else { T += 60 * k; J += int(T / 1440); T %= 1440 }
}
function lead(s) { sub(/[^ \t].*$/, "", s); return s }
# What follows the day name in a stamp: " 07:30 +1d -3d"
function tail(ts,    r) { r = substr(ts, 12, length(ts) - 12); sub(/^[ \t]+[^ \t0-9+.-]+/, "", r); return r }
# "<2026-10-11 Sun 07:30-08:00 +1d -3d>" -> the advanced stamp if it repeats, else ""
function advance(ts,    rest, r, typ, k, u, t0, tm, nt) {
    if (ts !~ /^<[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/) return ""
    rest = tail(ts)
    if (!match(rest, /(\.\+|\+\+|\+)[0-9]+[hdwmy]/)) return ""
    r = substr(rest, RSTART, RLENGTH); typ = r; sub(/[0-9].*$/, "", typ)
    k = r; sub(/^[.+]+/, "", k); u = substr(k, length(k)); k = k + 0
    if (k < 1) return ""
    T = match(rest, /^[ \t]+[0-9][0-9]?:[0-9][0-9]/) ? mins(substr(rest, RSTART + 1, RLENGTH - 1)) : -1
    if (u == "h" && T < 0) return ts                   # no time to move on a stamp without one
    t0 = T
    if (typ == ".+") { J = dj(today); if (u == "h") T = mins(now); step(k, u) }
    else {
        J = dj(substr(ts, 2, 10)); step(k, u)
        if (typ == "++" && u == "h")
            while (J < dj(today) || (J == dj(today) && T <= mins(now))) step(k, u)
        else if (typ == "++")
            while (J <= dj(today)) step(k, u)
    }
    if (T != t0 && match(rest, /[0-9][0-9]?:[0-9][0-9](-[0-9][0-9]?:[0-9][0-9])?/)) {
        tm = substr(rest, RSTART, RLENGTH); nt = hhmm(T)        # hour unit: the range moves along
        if (index(tm, "-")) nt = nt "-" hhmm((mins(substr(tm, index(tm, "-") + 1)) + T - t0 + 1440) % 1440)
        rest = substr(rest, 1, RSTART - 1) nt substr(rest, RSTART + RLENGTH)
    }
    return "<" ymd(J) " " dow(J) rest ">"
}
# Advance the stamps of a line (plan: only the SCHEDULED and DEADLINE stamps); REP counts
function advline(s, plan,    re, o, ms, ml, ts, key, nt) {
    re = plan ? "(SCHEDULED|DEADLINE):[ \t]*<[^>]*>" : "<[0-9][^>]*>"
    o = ""
    while (match(s, re)) {
        ms = RSTART; ml = RLENGTH                      # advance() overwrites them with match()
        ts = substr(s, ms, ml); key = ts; sub(/<.*/, "", key); sub(/^[^<]*/, "", ts)
        if ((nt = advance(ts)) != "") { REP++; ts = nt }
        o = o substr(s, 1, ms - 1) key ts; s = substr(s, ms + ml)
    }
    return o s
}
function pure(s) {                                    # a line made of active stamps only
    return s ~ /^[ \t]*<[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][^>]*>(([ \t]+|--)<[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][^>]*>)*[ \t]*$/
}
function stamp() { return "[" today " " dow(dj(today)) " " now "]" }
function q12(s) { s = "\"" s "\""; while (length(s) < 12) s = s " "; return s }
function isdone(k) { return k == "DONE" || k == "CANCELED" || k == "CANCELLED" }
{ L[NR] = $0 }
END {
    for (h = n; h > 0 && L[h] !~ /^\*+[ \t]/; h--) ;
    if (!h) exit 4                                         # no heading
    for (end = h + 1; end <= NR && L[end] !~ /^\*+[ \t]/; end++) ;
    for (pe = h + 1; pe < end && L[pe] ~ /^[ \t]*(SCHEDULED|DEADLINE|CLOSED):/; pe++) ;
    ds = (pe < end && pure(L[pe])) ? pe + 1 : pe          # the drawers follow the separate stamp line
    ps = pz = ls = 0
    for (re = ds; re < end && toupper(L[re]) ~ /^[ \t]*:(PROPERTIES|LOGBOOK):[ \t]*$/; re = j + 1) {
        for (j = re + 1; j < end && toupper(L[j]) !~ /^[ \t]*:END:[ \t]*$/; j++) ;
        if (j >= end) break                                # an unclosed drawer ends the sequence
        if (toupper(L[re]) ~ /PROPERTIES/) { ps = re; pz = j } else ls = re
    }

    if (cmd == "extras" || cmd == "restore") {
        for (i = h + 1; i < pe; i++)
            if (match(L[i], toupper(a1) ":[ \t]*<[^>]*>")) {
                s = substr(L[i], RSTART, RLENGTH); ts = s; sub(/^[^<]*/, "", ts)
                if (cmd == "extras") { printf "%s", tail(ts); exit 3 }
                if (tail(ts) != "" || a2 == "") exit 3
                L[i] = substr(L[i], 1, RSTART + RLENGTH - 2) a2 ">" substr(L[i], RSTART + RLENGTH)
                for (i = 1; i <= NR; i++) print L[i]
                exit 0
            }
        exit 3
    }

    if (cmd == "event") {
        for (i = h + 1; i < pe; i++) { L[i] = advline(L[i], 1); print L[i] > msg }
        if (ds > pe) { L[pe] = advline(L[pe], 0); print L[pe] > msg }
        else if (re < end && pure(L[re])) { L[re] = advline(L[re], 0); print L[re] > msg }   # older layout
        if (!REP) exit 3
        for (i = 1; i <= NR; i++) print L[i]
        exit 0
    }

    # done: is the heading finished, with a repeating planning?
    if (!match(L[h], /^\*+[ \t]+(DONE|CANCELED|CANCELLED)([ \t]|$)/)) exit 3
    old = L[h]; sub(/^\*+[ \t]+/, "", old); sub(/[ \t].*$/, "", old)
    head = L[h]; sub(old, a1 != "" && !isdone(a1) ? a1 : "TODO", head)   # only the first keyword
    np = 0
    for (i = h + 1; i < pe; i++) {
        s = advline(L[i], 1); ind = lead(s)
        gsub(/[ \t]*CLOSED:[ \t]*[[<][^]>]*[]>]/, "", s)                  # CLOSED goes away
        if (s ~ /[^ \t]/) { sub(/^[ \t]+/, "", s); PL[++np] = ind s }
    }
    if (!REP) exit 3
    lr = ":LAST_REPEAT: " stamp()
    st = "- State " q12(a2 != "" ? a2 : old) " from " q12(a1 != "" ? a1 : "TODO") " " stamp()
    di = np ? lead(PL[1]) : ""                                           # indent of new drawers

    for (i = 1; i < h; i++) O[++no] = L[i]
    O[++no] = head
    for (i = 1; i <= np; i++) { O[++no] = PL[i]; print PL[i] > msg }
    for (i = pe; i < ds; i++) O[++no] = L[i]                             # the separate stamp line
    if (!ps) {                                                          # PROPERTIES first among the drawers
        O[++no] = di ":PROPERTIES:"; O[++no] = di lr; O[++no] = di ":END:"; lr = ""
        if (!ls) { O[++no] = di ":LOGBOOK:"; O[++no] = di st; O[++no] = di ":END:" }
    }
    for (i = ds; i < re; i++) {
        if (ps && i > ps && i < pz && L[i] ~ /^[ \t]*:LAST_REPEAT:/) { O[++no] = lead(L[i]) lr; lr = ""; continue }
        if (i == pz && lr != "") O[++no] = lead(L[ps]) lr
        O[++no] = L[i]
        if (i == ls) O[++no] = lead(L[ls]) st                           # newest first
        if (i == pz && !ls) { O[++no] = lead(L[ps]) ":LOGBOOK:"; O[++no] = lead(L[ps]) st; O[++no] = lead(L[ps]) ":END:" }
    }
    for (i = re; i <= NR; i++) O[++no] = L[i]
    for (i = 1; i <= no; i++) print O[i]
}' "$file" > "$tmp" && rc=0 || rc=$?

case $rc in
    0)
        [ -z "$(tail -c1 "$file")" ] || { printf '%s' "$(cat "$tmp")" > "$tmp.x"; mv "$tmp.x" "$tmp"; }
        cat "$tmp" > "$file"
        [ ! -f "$tmp.msg" ] || cat "$tmp.msg"
        ;;
    3) [ "$cmd" = extras ] && { cat "$tmp"; exit 0; }; exit 3 ;;
    4) die err_no_heading ;;
    *) exit "$rc" ;;
esac
