# celorga-draw.awk -- drawing helpers shared by the agenda and the focus screen.
# Scripts put this file in front of their own awk program; the program must
# define the variable W (frame width) and the function emit(TEXT, TARGET).
# Widths are character counts: in a UTF-8 locale gawk counts characters
# with length() (a Turkish letter is 1). Double-width characters (emoji)
# can shift the alignment by a column; the frames avoid them on purpose.

# Message catalog (celorga-lang.sh): -v catf=<lang tsv> -v catdef=<en tsv>;
# English first, the chosen language overrides. tx("key") -> text.
BEGIN { if (catdef != "") txload(catdef); if (catf != "") txload(catf) }
function txload(f,    l, i) {
    while ((getline l < f) > 0)
        if (l !~ /^#/ && (i = index(l, "\t"))) TX[substr(l, 1, i - 1)] = substr(l, i + 1)
    close(f)
}
function tx(k) { return (k in TX) ? TX[k] : k }
function pctf(p) { return sprintf(tx("pct"), p) }   # "50%" or "%50" by language

function rep(c, n,    r) { r = ""; while (n-- > 0) r = r c; return r }
function pad(s, n) { return s rep(" ", n - length(s)) }
function trunc(s, n) { return length(s) <= n ? s : substr(s, 1, n - 1) "…" }

# Two parts, left and right aligned, n characters in all; the left one is cut if needed.
function spread(l, r, n) {
    if (r == "") return pad(trunc(l, n), n)
    l = trunc(l, n - length(r) - 1)
    return l rep(" ", n - length(l) - length(r)) r
}

# Minutes -> "55m", "2h", "1h30m"
function dur(m) {
    m = int(m + 0.5)
    if (m < 60) return m "m"
    return int(m / 60) "h" (m % 60 ? sprintf("%02dm", m % 60) : "")
}

# A progress bar of n characters (done/total); unfinished work never fills it
function bar(done, total, n,    f) {
    f = total > 0 ? int(done * n / total + 0.5) : 0
    if (f >= n) f = done < total ? n - 1 : n
    return rep("█", f) rep("░", n - f)
}

# Percentage, rounded like the [%] cookie of celorga (2/3 -> 67); unfinished
# work never shows 100: the bar color comes from it, 100 = done (celorga-focus.kak)
function pct(done, total,    p) {
    p = total > 0 ? int(done * 100 / total + 0.5) : 0
    return p >= 100 && done < total ? 99 : p
}

# Header box with round corners (3 lines); the middle line may have a target
function header(l, r, target) {
    emit("╭" rep("─", W - 2) "╮", "")
    emit("│ " spread(l, r, W - 4) " │", target)
    emit("╰" rep("─", W - 2) "╯", "")
}

# Titled box: box_top, box_row (for every line), box_end
function box_top(t) { emit("┌─ " t " " rep("─", W - 5 - length(t)) "┐", "") }
function box_row(s, target) { emit("│ " pad(trunc(s, W - 4), W - 4) " │", target) }
function box_end() { emit("└" rep("─", W - 2) "┘", "") }
