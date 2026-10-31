#!/bin/sh
# celorga-focus.sh FILE LINE WIDTH OUT [TITLE]
#
# The focus screen of one task (inspired by Emacs org-focus-hud): heading,
# path, plan, effort and clocked time, checklist, subtasks, LOGBOOK. Writes
# the text to OUT; kakoune commands on stdout:
#   celorga_focus_targets  per screen line "" | cb:N (checklist item) |
#                          li:N (plain item) | task:N (the task heading or a
#                          subtask) | log:N
#   celorga_focus_line     the task heading line -- when LINE is no longer a
#                          heading (the file changed outside) TITLE is looked up
#   celorga_focus_title, celorga_focus_parent, celorga_focus_cursor
# Data: celorga compile corpus (state, effort, CLOCK total, planning,
# subheadings) + the file itself (checklist items and LOGBOOK; celorga does
# not give them line by line). Texts and dates in CELORGA_LANG
# (celorga-lang.sh). CELORGA_TODAY / CELORGA_NOW: for the tests.
set -eu

here=$(dirname "$0")
. "$here/celorga-lang.sh"
file=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
line=$2
W=$3
out=$4
want=${5:-}
today=${CELORGA_TODAY:-$(date +%F)}
now=${CELORGA_NOW:-$(date +%H:%M)}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

celorga compile corpus --dir "$(dirname "$file")" --file "$file" --format json > "$tmp/c.json" 2>/dev/null ||
    die err_corpus_failed

# N: the task; A: earlier headings (for the path); C: direct subheadings
jq -r --argjson n "$line" --arg want "$want" '
  ([.nodes[] | select(.kind == "heading")] | sort_by(.sourceRange.startLine)) as $hs
  | (($hs | map(select(.sourceRange.startLine == $n)) | first)
     // ($hs | map(select($want != "" and .title == $want)) | first)) as $t
  | if $t == null then empty else
      (["N", ($t.sourceRange.startLine | tostring), ($t.todo // ""), $t.title, ($t.level | tostring),
        (($t.effort.minutes // 0) | tostring), ([$t.clocks[]?.minutes] | add // 0 | tostring),
        ([$t.planning[]? | select(.kind == "SCHEDULED") | .raw] | first // ""),
        ([$t.planning[]? | select(.kind == "DEADLINE") | .raw] | first // ""),
        (($t.checkboxProgress.checked // 0) | tostring), (($t.checkboxProgress.total // 0) | tostring)]),
      ($hs[] | select(.sourceRange.startLine < $t.sourceRange.startLine)
        | ["A", (.sourceRange.startLine | tostring), (.level | tostring), .title]),
      ($hs[] | select(.level == $t.level + 1 and .sourceRange.startLine > $t.sourceRange.startLine
                      and .sourceRange.startLine <= $t.sourceRange.endLine)
        | ["C", (.sourceRange.startLine | tostring), (.todo // ""), .title])
    end
  | @tsv' "$tmp/c.json" > "$tmp/node.tsv"
h=$(awk -F '\t' '$1 == "N" { print $2 }' "$tmp/node.tsv")
[ -n "$h" ] || die fo_not_found

tags=$("$here/celorga-tags.sh" "$tmp/c.json" | awk -F '\t' -v h="$h" '$2 == h { print $3; exit }')

# Dates with the catalog names ("Fri 9 Oct"); differences are computed in awk.
day() { printf '%s' "$1" | grep -o '[0-9]\{4\}-[0-9][0-9]-[0-9][0-9]' | head -n 1 || :; }
sched=$(awk -F '\t' '$1 == "N" { print $8 }' "$tmp/node.tsv")
dead=$(awk -F '\t' '$1 == "N" { print $9 }' "$tmp/node.tsv")
sday=$(day "$sched")
dday=$(day "$dead")
sfmt=$([ -z "$sday" ] || ldate "$sday" '+%a %-d %b')
dfmt=$([ -z "$dday" ] || ldate "$dday" '+%a %-d %b')
tfmt=$(ldate "$today" '+%a %-d %b')

awk -F '\t' -v W="$W" -v out="$out" -v nodef="$tmp/node.tsv" -v fname="$(basename "$file")" \
    -v tags="$tags" -v today="$today" -v now="$now" -v tfmt="$tfmt" \
    -v sched="$sched" -v sday="$sday" -v sfmt="$sfmt" -v dead="$dead" -v dday="$dday" -v dfmt="$dfmt" \
    -v catf="$CAT" -v catdef="$CAT_EN" "$(cat "$here/celorga-draw.awk")"'
function jdn(s,    y, m, d, a) {
    y = substr(s, 1, 4) + 0; m = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
    a = int((14 - m) / 12); y = y + 4800 - a; m = m + 12 * a - 3
    return d + int((153 * m + 2) / 5) + 365 * y + int(y / 4) - int(y / 100) + int(y / 400) - 32045
}
function kq(s) { gsub(/\047/, "\047\047", s); return "\047" s "\047" }
function emit(text, target) { print text > out; nl++; targets = targets " " kq(target) }
function closed(t) { return t == "DONE" || t == "CANCELED" || t == "CANCELLED" }
function info(label, l, r,    s) {
    s = "  " pad(label, 10) spread(l, r, W - 12)
    sub(/ +$/, "", s)
    emit(s, "")
}
function every(s,    r, k, n, U, V) {            # "<.. +1d>" -> " · ↻ every day (+1d)"
    if (!match(s, /[.+]?\+[0-9]+[hdwmy]/)) return ""
    r = substr(s, RSTART, RLENGTH); k = r; sub(/^[.+]+/, "", k)
    n = index("hdwmy", substr(k, length(k))); k = k + 0
    split(tx("units_1"), U, " "); split(tx("units_n"), V, " ")
    return " · ↻ " (k == 1 ? sprintf(tx("fo_every_1"), U[n]) : sprintf(tx("fo_every_n"), k, V[n])) " (" r ")"
}
function ago(d,    n) {                        # "today", "tomorrow", "Fri 2 Oct (3 days ago)"
    n = jdn(d) - jdn(today)
    if (n == 0) return tx("date_today")
    if (n == 1) return tx("date_tomorrow")
    if (n == -1) return tx("date_yesterday")
    return (d == sday ? sfmt : dfmt) " (" sprintf(tx(n > 0 ? "date_days_later" : "date_days_ago"), n > 0 ? n : -n) ")"
}
function stamp(s,    d, t) {                   # "<2026-10-09 Fri 14:18>" -> "09.10 14:18"
    if (!match(s, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) return ""
    d = substr(s, RSTART, 10)
    t = match(s, /[0-9][0-9]?:[0-9][0-9]/) ? " " substr(s, RSTART, RLENGTH) : ""
    return substr(d, 9, 2) "." substr(d, 6, 2) t
}
function sortkey(s) {                          # to sort LOGBOOK entries by time
    return match(s, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][^]>]*/) ? substr(s, RSTART, RLENGTH) : ""
}

FILENAME == nodef {
    if ($1 == "N") {
        h = $2 + 0; todo = $3; title = $4; L = $5 + 0; effort = $6 + 0; clocked = $7 + 0
        pchk = $10 + 0; ptot = $11 + 0
    }
    else if ($1 == "A") {
        anc[$3 + 0] = $4; ancl[$3 + 0] = $2
        for (k = $3 + 1; k in anc; k++) { delete anc[k]; delete ancl[k] }
    }
    else if ($1 == "C") { nc++; C_line[nc] = $2; C_todo[nc] = $3; C_title[nc] = $4 }
    next
}

# --- the file: only the body of the heading itself (up to the first subheading) ---
FNR <= h || stop { next }
/^\*+[ \t]/ { stop = 1; next }
/^[ \t]*:LOGBOOK:[ \t]*$/ { inlog = 1; next }
/^[ \t]*:END:[ \t]*$/ { inlog = indrawer = 0; next }
/^[ \t]*:[A-Za-z_-]+:[ \t]*$/ && !inlog { indrawer = 1; next }
indrawer { next }
inlog {
    if ($0 ~ /^[ \t]*CLOCK:/) next
    if (match($0, /^[ \t]*- /)) {
        e = $0; sub(/^[ \t]*- /, "", e)
        ne++; E_line[ne] = FNR; E_key[ne] = sortkey(e); E_when[ne] = stamp(e)
        if (e ~ /^State /) {
            split(e, q, "\"")
            E_text[ne] = q[2] (q[4] != "" ? " ← " q[4] : "")
        } else {
            sub(/[ \t]*[<[][0-9][0-9][0-9][0-9]-[^]>]*[]>].*$/, "", e)    # the entry title: "CLOSING NOTE"
            E_text[ne] = ""; E_kind[ne] = e
        }
    } else if (ne && $0 ~ /[^ \t]/) {
        t = $0; sub(/^[ \t]+/, "", t)
        E_text[ne] = E_text[ne] (E_text[ne] == "" ? "" : " ") t
    }
    next
}
/^[ \t]*(SCHEDULED|DEADLINE|CLOSED):/ { next }
match($0, /^[ \t]*([-+]|[0-9]+[.)])[ \t]+/) || match($0, /^[ \t]+\*[ \t]+/) {
    ind = $0; sub(/[^ \t].*$/, "", ind)
    t = substr($0, RLENGTH + 1)
    ni++; I_line[ni] = FNR; I_ind[ni] = length(ind)
    if (match(t, /^\[[ xX-]\][ \t]*/)) {
        I_st[ni] = substr(t, 2, 1); I_text[ni] = substr(t, RLENGTH + 1)
        cbn++; if (I_st[ni] ~ /[xX]/) cbx++
    } else {
        I_st[ni] = ""; I_text[ni] = t
    }
}

END {
    # header
    header((todo != "" ? todo " " : "") title, now " · " tfmt, "task:" h)
    path = fname
    for (k = 1; k < L; k++) if (k in anc) { path = path " › " anc[k]; parent = ancl[k] }
    info(tx("fo_path"), path, tags)
    # checklist progress: the same number as the progress cookie in the file
    # (celorga, items in subheadings included); "N/M" plus the percentage
    # picks the bar color
    if (ptot > 0)
        info(tx("fo_progress"), "[" bar(pchk, ptot, 20) "] " pchk "/" ptot "  " pctf(pct(pchk, ptot)), "")
    # schedule and deadline
    if (sday != "") {
        p = ago(sday)
        if (match(sched, /[0-9][0-9]?:[0-9][0-9](-[0-9][0-9]?:[0-9][0-9])?/)) {
            t = substr(sched, RSTART, RLENGTH); sub(/-/, "–", t); p = p " " t
        }
        if (!closed(todo) && jdn(sday) < jdn(today)) p = p ", " tx("fo_late")
        info(tx("fo_plan"), p every(sched), "")
    }
    if (dday != "") {
        n = jdn(dday) - jdn(today)
        p = dfmt
        if (!closed(todo))
            p = p " (" (n == 1 ? tx("fo_day_left") : n > 1 ? sprintf(tx("fo_days_left"), n) : \
                        n == 0 ? tx("date_today") : n == -1 ? tx("fo_day_over") : sprintf(tx("fo_days_over"), -n)) ")"
        info(tx("fo_deadline"), p every(dead), "")
    }
    # effort: when not set, how to set it (the bar is drawn against the effort)
    if (effort > 0)
        info(tx("fo_effort"), "[" bar(clocked, effort, 20) "] " dur(clocked) " / " dur(effort) "  " \
             pctf(pct(clocked, effort)) (clocked > effort ? "  " tx("fo_exceeded") : ""), "")
    else
        info(tx("fo_effort"), tx("fo_effort_none") (clocked > 0 ? " · " sprintf(tx("fo_clocked"), dur(clocked)) : ""), "")

    # checklist (nesting depth: from the last item with a smaller indent)
    if (ni) {
        emit("", "")
        box_top(cbn ? tx("fo_checklist") " " (cbx + 0) "/" cbn : tx("fo_list"))
        for (i = 1; i <= ni; i++) {
            d = 0
            for (j = i - 1; j >= 1; j--) if (I_ind[j] < I_ind[i]) { d = D[j] + 1; break }
            D[i] = d
            if (I_st[i] != "") {
                box_row(rep("  ", d) "[" (I_st[i] == "x" ? "X" : I_st[i]) "] " I_text[i], "cb:" I_line[i])
                if (!cur && I_st[i] !~ /[xX]/) cur = nl
            } else
                box_row(rep("  ", d) "• " I_text[i], "li:" I_line[i])
        }
        box_end()
    }
    # subtasks
    if (nc) {
        dn = 0
        for (i = 1; i <= nc; i++) if (closed(C_todo[i])) dn++
        emit("", "")
        box_top(tx("fo_subtasks") (dn ? " " dn "/" nc : ""))
        for (i = 1; i <= nc; i++) {
            box_row("• " (C_todo[i] != "" ? C_todo[i] " " : "") C_title[i], "task:" C_line[i])
            if (!cur && !closed(C_todo[i]) && !cbn) cur = nl
        }
        box_end()
    }
    # log: newest first, at most 6
    if (ne) {
        for (a = 1; a <= ne; a++) O[a] = a
        for (a = 1; a <= ne; a++) for (b = a + 1; b <= ne; b++)
            if (E_key[O[b]] > E_key[O[a]]) { t = O[a]; O[a] = O[b]; O[b] = t }
        emit("", "")
        box_top(tx("fo_log"))
        for (a = 1; a <= ne && a <= 6; a++) {
            i = O[a]
            box_row(pad(E_when[i], 13) (E_text[i] != "" ? E_text[i] : E_kind[i]), "log:" E_line[i])
        }
        if (ne > 6) box_row(sprintf(tx("fo_more"), ne - 6), "")
        box_end()
    }
    if (!ni && !nc && !ne) { emit("", ""); emit("  " tx("fo_empty"), "") }
    # key hints, on more lines when they do not fit
    emit("", "")
    nk = split(tx("fo_keys"), K, "|")
    s = ""
    for (k = 1; k <= nk; k++) {
        if (s != "" && length(s) + 3 + length(K[k]) > W - 2) { emit("  " s, ""); s = "" }
        s = s (s == "" ? "" : " · ") K[k]
    }
    emit("  " s, "")

    close(out)
    print "set-option buffer celorga_focus_targets" targets
    print "set-option global celorga_focus_line " h
    print "set-option global celorga_focus_title " kq(title)
    print "set-option global celorga_focus_parent " (parent + 0)
    print "set-option buffer celorga_focus_cursor " (cur ? cur : 2)
}' "$tmp/node.tsv" "$file"
