#!/bin/sh
# celorga-agenda.sh week DIR OUT WIDTH TAG FROM DAYS
# celorga-agenda.sh todo DIR OUT WIDTH TAG
#
# Writes the agenda buffer's text to OUT; kakoune commands on stdout:
#   celorga_agenda_targets     "FILE:LINE" or "" for every line on screen
#   celorga_agenda_today_line  the line the cursor goes to
#   celorga_agenda_alltags     every tag in the directory (filter completions)
#
#   week: Emacs org-agenda's weekly view, from "celorga agenda --format
#         json". When today is in view, unfinished past items also stand
#         under today as "Nd late" / "Nd overdue", upcoming deadlines as
#         "in Nd" (celorga's deadlineWarning: 14 days or the stamp's -Nd,
#         also outside the visible range; celorga 0.9.1+). Days without
#         items are shown too.
#   todo: Emacs org-todo-list: every open TODO ("celorga compile corpus").
#
# Same look as the focus screen (celorga-draw.awk): header box, day
# stripes, a checklist / effort progress line under open items.
# Tags are inherited (celorga-tags.sh); a non-empty TAG keeps only items
# carrying it. Category (on the right) = file name. Texts and day names in
# CELORGA_LANG (celorga-lang.sh). CELORGA_TODAY: a fixed "today" for tests.
set -eu

view=$1
out=$3
W=$4
tag=${5:-}
here=$(dirname "$0")
. "$here/celorga-lang.sh"
# One form (trailing "/", relative paths): celorga's file paths and the tag
# matching rely on it.
dir=$(cd "$2" 2>/dev/null && pwd) || die err_no_dir "$2"
today=${CELORGA_TODAY:-$(date +%F)}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The corpus (tag inheritance, progress; the todo view's data) runs in parallel with celorga agenda.
celorga compile corpus --dir "$dir" --recursive --format json > "$tmp/corpus.json" 2>/dev/null &
corpus=$!

: > "$tmp/days.tsv"
if [ "$view" = week ]; then
    from=$6
    span=$7
    to=$(date -d "$from +$((span - 1)) day" +%F)
    # --today: celorga's "today" is ours (CELORGA_TODAY in tests); the
    # upcoming deadline warnings (deadlineWarning) land under it.
    if ! celorga agenda --dir "$dir" --recursive --from "$from" --to "$to" --today "$today" \
            --format json > "$tmp/agenda.json" 2> "$tmp/err"; then
        die err_agenda_failed "$(head -c 300 "$tmp/err")"
    fi
    # Row: SECTION DATE KIND KEYWORD TIME FILE LINE HEADLINE TAGS DAYS_LEFT
    # SECTION: O = before FROM (celorga's "overdue"), D = in range, W = an
    # upcoming deadline warning under today (the deadline is also a D row on
    # its own day). line counts from 0.
    jq -r '
      def row($sec; $d):
        [$sec, $d, (.kind // ""), (.todo // ""), (.time // ""), .file,
         ((.line // 0) + 1 | tostring), .headline,
         ((.tags // []) | if length > 0 then ":" + join(":") + ":" else "" end)];
      (.overdue[]? | .date as $d | .items[] | row("O"; $d) + [""]),
      (.days[]?    | .date as $d | .items[]
         | row(if .deadlineWarning then "W" else "D" end; $d) + [(.deadlineWarning.daysUntil // "" | tostring)])
      | @tsv' "$tmp/agenda.json" > "$tmp/items.tsv"
    i=0
    while [ "$i" -lt "$span" ]; do
        d=$(date -d "$from +$i day" +%F)
        printf '%s\t%s\n' "$d" "$(ldate "$d" '+%A %-d %B')"
        i=$((i + 1))
    done > "$tmp/days.tsv"
    if [ "${from%-*}" = "${to%-*}" ]; then
        range="$(ldate "$from" '+%-d') – $(ldate "$to" '+%-d %B %Y')"
    elif [ "${from%%-*}" = "${to%%-*}" ]; then
        range="$(ldate "$from" '+%-d %B') – $(ldate "$to" '+%-d %B %Y')"
    else
        range="$(ldate "$from" '+%-d %B %Y') – $(ldate "$to" '+%-d %B %Y')"
    fi
    title="$(t ag_title) · $range"
fi

if wait "$corpus"; then
    "$here/celorga-tags.sh" "$tmp/corpus.json" > "$tmp/tags.tsv" || : > "$tmp/tags.tsv"
    # Progress: FILE LINE CHECKED TOTAL EFFORT_MIN CLOCKED_MIN
    jq -r '.rootDir as $r | .nodes[] | select(.kind == "heading")
      | [($r + "/" + .file), (.sourceRange.startLine | tostring),
         ((.checkboxProgress.checked // 0) | tostring), ((.checkboxProgress.total // 0) | tostring),
         ((.effort.minutes // 0) | tostring), ([.clocks[]?.minutes] | add // 0 | tostring)]
      | @tsv' "$tmp/corpus.json" > "$tmp/progress.tsv"
    # Repeaters: FILE LINE KIND BASE_DATE REPEATER (the agenda JSON has no base date)
    jq -r '.rootDir as $r | .nodes[] | select(.kind == "heading") | .file as $f | .sourceRange.startLine as $l
      | .planning[]? | select(.kind == "SCHEDULED" or .kind == "DEADLINE")
      | (.raw | capture("<(?<d>[0-9]{4}-[0-9]{2}-[0-9]{2})[^>]*?(?<rep>[.+]?\\+[0-9]+[hdwmy])")?) as $m
      | select($m != null) | [($r + "/" + $f), ($l | tostring), .kind, $m.d, $m.rep]
      | @tsv' "$tmp/corpus.json" > "$tmp/repeat.tsv"
elif [ "$view" = todo ]; then
    die err_corpus_failed
else
    : > "$tmp/tags.tsv"            # go on without inheritance and progress
    : > "$tmp/progress.tsv"
    : > "$tmp/repeat.tsv"
fi

if [ "$view" = todo ]; then
    jq -r '.rootDir as $r | .nodes[]
      | select(.kind == "heading" and .todo != null
               and (.todo | IN("DONE", "CANCELED", "CANCELLED") | not))
      | ["T", "", "", .todo, "", ($r + "/" + .file), (.sourceRange.startLine | tostring), .title,
         ((.tags // []) | if length > 0 then ":" + join(":") + ":" else "" end)]
      | @tsv' "$tmp/corpus.json" | sort -t "$(printf '\t')" -k6,6 -k7,7n > "$tmp/items.tsv"
fi

awk -F '\t' -v view="$view" -v today="$today" -v out="$out" -v tag="$tag" -v W="$W" \
    -v title="${title:-}" -v catf="$CAT" -v catdef="$CAT_EN" "$(cat "$here/celorga-draw.awk")"'
function jdn(s,    y, m, d, a) {   # date -> day number (for differences)
    y = substr(s, 1, 4) + 0; m = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
    a = int((14 - m) / 12); y = y + 4800 - a; m = m + 12 * a - 3
    return d + int((153 * m + 2) / 5) + 365 * y + int(y / 4) - int(y / 100) + int(y / 400) - 32045
}
function kq(s) { gsub(/\047/, "\047\047", s); return "\047" s "\047" }
function category(f) { sub(/^.*\//, "", f); sub(/\.org2?$/, "", f); return f }
function closed(t) { return t == "DONE" || t == "CANCELED" || t == "CANCELLED" }
function emit(text, target) {
    nlines++
    print text > out
    targets = targets " " kq(target)
}
# Item line (12-character label column in the week view) + progress if open
function item(i, label,    k, l, r, s, b) {
    l = (I_todo[i] != "" ? I_todo[i] " " : "") I_head[i]
    r = (I_tags[i] != "" ? I_tags[i] "  " : "") category(I_file[i])
    s = view == "week" ? "   " pad(label, 12) " " : "   "
    emit(s spread(l, r, W - length(s)), I_file[i] ":" I_line[i])
    k = I_file[i] SUBSEP I_line[i]
    if (closed(I_todo[i]) || !(k in P_tot)) return
    # The bar shows checklist progress, else effort; next to it what exists.
    # "N/M" plus the percentage picks the checklist bar color (celorga-focus.kak).
    if (P_tot[k] > 0) { b = bar(P_chk[k], P_tot[k], 20); s = P_chk[k] "/" P_tot[k] " " pctf(pct(P_chk[k], P_tot[k])) }
    else if (P_eff[k] > 0) { b = bar(P_clk[k], P_eff[k], 20); s = "" }
    else return
    if (P_eff[k] > 0) s = s (s != "" ? " · " : "") dur(P_clk[k]) " / " dur(P_eff[k])
    else if (P_clk[k] > 0) s = s " · " dur(P_clk[k])
    emit(rep(" ", view == "week" ? 16 : 5) b " " s, I_file[i] ":" I_line[i])
}
# Repeating items as in Emacs (org-agenda-get-scheduled): on past days only
# on the base date, today once as "Nd late" (counted from the base) when the
# base is past, on future days at every repeat. Base = the date in the stamp
# (it moves on when the task is done).
function rkey(i) { return I_file[i] SUBSEP I_line[i] SUBSEP I_kind[i] }
function own(i, d,    k) {
    k = rkey(i)
    if (!(k in RB)) return 1
    if (d < today) return d == RB[k]
    if (d == today) return RB[k] >= today
    return 1
}
function own_label(i) {
    if (I_kind[i] == "DEADLINE") return tx("ag_due")
    return I_time[i]
}

FILENAME ~ /tags\.tsv$/ {
    ET[$1 SUBSEP $2] = $3
    na = split($3, ta, ":")
    for (k = 1; k <= na; k++) if (ta[k] != "") ALL[ta[k]] = 1
    next
}
FILENAME ~ /progress\.tsv$/ {
    k = $1 SUBSEP $2; P_chk[k] = $3 + 0; P_tot[k] = $4 + 0; P_eff[k] = $5 + 0; P_clk[k] = $6 + 0
    next
}
FILENAME ~ /repeat\.tsv$/ { RB[$1 SUBSEP $2 SUBSEP $3] = $4; next }
FILENAME ~ /days\.tsv$/ { nd++; D_date[nd] = $1; D_hdr[nd] = $2; next }
{
    tg = (($6 SUBSEP $7) in ET) ? ET[$6 SUBSEP $7] : $9
    if (tag != "" && index(tg, ":" tag ":") == 0) next
    n++
    I_sec[n] = $1; I_date[n] = $2; I_kind[n] = $3; I_todo[n] = $4
    I_time[n] = $5; I_file[n] = $6; I_line[n] = $7; I_head[n] = $8; I_tags[n] = tg; I_left[n] = $10
}
END {
    filt = (tag != "") ? tx("ag_filter") " :" tag ":" : ""
    if (view == "todo") {
        header(tx("ag_todo_title") " · " (n + 0), filt)
        for (i = 1; i <= n; i++) item(i, "")
        if (n == 0) emit("   " tx("ag_no_todo"), "")
        today_line = n ? 4 : 1
    } else {
        tj = jdn(today)
        header(title, filt)
        for (k = 1; k <= nd; k++) {
            d = D_date[k]
            emit(" ▌" D_hdr[k] (d == today ? " · " tx("ag_today") : ""), "")
            if (d == today) today_line = nlines
            # items of the day itself: timed ones first (by time), then the rest
            m = 0
            for (i = 1; i <= n; i++)
                if (I_sec[i] == "D" && I_date[i] == d && I_time[i] != "" && own(i, d)) ord[++m] = i
            for (a = 1; a <= m; a++) for (b = a + 1; b <= m; b++)
                if (I_time[ord[b]] < I_time[ord[a]]) { t = ord[a]; ord[a] = ord[b]; ord[b] = t }
            for (a = 1; a <= m; a++) item(ord[a], own_label(ord[a]))
            for (i = 1; i <= n; i++)
                if (I_sec[i] == "D" && I_date[i] == d && I_time[i] == "" && own(i, d)) item(i, own_label(i))
            if (d != today) continue
            # today: unfinished past items (before the range and inside it)
            for (i = 1; i <= n; i++) {
                if (closed(I_todo[i])) continue
                if ((rk = rkey(i)) in RB) {                    # repeating: once, from the base
                    if (rk in carried || RB[rk] >= today) continue
                    carried[rk] = 1; ago = tj - jdn(RB[rk])
                } else if (I_sec[i] == "O" || I_date[i] < today) ago = tj - jdn(I_date[i])
                else continue
                item(i, sprintf(tx(I_kind[i] == "DEADLINE" ? "ag_overdue" : "ag_late"), ago))
            }
            # today: upcoming deadlines (celorga warnings), nearest first.
            # A repeating deadline with a past base is "Nd overdue" above;
            # celorga also warns about its next repeat, Emacs shows only the delay.
            m = 0
            for (i = 1; i <= n; i++) {
                if (I_sec[i] != "W" || closed(I_todo[i])) continue
                if ((rk = rkey(i)) in RB && RB[rk] < today) continue
                ord[++m] = i
            }
            for (a = 1; a <= m; a++) for (b = a + 1; b <= m; b++)
                if (I_left[ord[b]] + 0 < I_left[ord[a]] + 0) { t = ord[a]; ord[a] = ord[b]; ord[b] = t }
            for (a = 1; a <= m; a++) item(ord[a], sprintf(tx("ag_left"), I_left[ord[a]]))
        }
    }
    close(out)
    print "set-option buffer celorga_agenda_targets" targets
    print "set-option buffer celorga_agenda_today_line " (today_line + 0)
    # the tag list sorted (awk arrays have no order)
    nt = 0
    for (t in ALL) T[++nt] = t
    for (a = 1; a <= nt; a++) for (b = a + 1; b <= nt; b++) if (T[b] < T[a]) { t = T[a]; T[a] = T[b]; T[b] = t }
    all = ""
    for (a = 1; a <= nt; a++) all = all " " kq(T[a])
    print "set-option buffer celorga_agenda_alltags" all
}' "$tmp/tags.tsv" "$tmp/progress.tsv" "$tmp/repeat.tsv" "$tmp/days.tsv" "$tmp/items.tsv"
