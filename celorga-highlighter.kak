#===================================================
# celorga -- highlighting the grammar cannot express
#
# The text of a checked checkbox item is struck through. The grammar cannot
# do it: giallo makes its faces from the theme, a scope cannot get
# "strikethrough". The face has no color, only +s: Kakoune merges faces, so
# the giallo color stays. (giallo refreshes only its own highlighter, so
# recoloring does not affect this rule.)
#
# Progress cookies ([2/4], [50%]) show as colored bars (like Emacs
# org-modern): "███░░░░░░░ 2/4". The text in the file does not change, only
# the display. Color classes as on the focus screen and in the agenda
# (OrgProgress*, celorga-focus.kak). The first cookie of a heading or item
# line; an empty cookie ([/], [%]) stays as it is, celorga fills it on the
# first checkbox operation. The percentage follows celorga_lang (pct).
#===================================================

set-face global OrgCheckboxDone +s

declare-option -hidden range-specs celorga_cookie_bars
declare-option -hidden int celorga_cookie_bars_ts -1

hook global WinSetOption filetype=org2 %{
    # Item start: celorga_item_re (celorga-editor-operations.kak). [^\n]: in a
    # Kakoune regex "." also matches the newline, lines would be joined.
    add-highlighter -override window/celorga-checkbox-done regex "%opt{celorga_item_re}\[[Xx]\]\h+([^\n]*)$" 1:OrgCheckboxDone
    add-highlighter -override window/celorga-cookie-bars replace-ranges celorga_cookie_bars
    hook -group celorga-cookie-bars window NormalIdle .* celorga-cookie-bars
    celorga-cookie-bars
    hook -once window WinSetOption filetype=.* %{
        try %{ remove-highlighter window/celorga-checkbox-done }
        try %{ remove-highlighter window/celorga-cookie-bars }
        remove-hooks window celorga-cookie-bars
    }
}

# On every NormalIdle: nothing to do when the buffer has not changed. (The
# timestamp of the range-specs itself cannot be used: Kakoune updates it
# while drawing.)
define-command -hidden celorga-cookie-bars %{
    evaluate-commands %sh{
        [ "$kak_timestamp" = "$kak_opt_celorga_cookie_bars_ts" ] || echo celorga-cookie-bars-update
    }
}

define-command -hidden celorga-cookie-bars-update %{
    set-option buffer celorga_cookie_bars_ts %val{timestamp}
    set-option buffer celorga_cookie_bars %val{timestamp}
    # A selection from the line start to the end of the cookie; the cookie
    # ends the selection. (?<!\]) (?!\]): link descriptions like [[link][1/2]]
    # are not cookies. A lone % inside double quotes is a parse error: %%.
    try %{ evaluate-commands -draft -save-regs / %{
        set-register / "(?:^\*+\h|%opt{celorga_item_re})[^\n]*?(?<!\])\[\d+(?:/\d+|%%)\](?!\])"
        execute-keys '%s<ret>'
        evaluate-commands %sh{
            eval "set -- $kak_quoted_selections"
            lang=$kak_opt_celorga_dir/lang
            printf '%s\n' "$@" | awk -v descs="$kak_selections_desc" \
                -v catf="$lang/$kak_opt_celorga_lang.tsv" -v catdef="$lang/en.tsv" "$(cat "$kak_opt_celorga_dir/celorga-draw.awk")"'
            function kq(s) { gsub(/\047/, "\047\047", s); return "\047" s "\047" }
            # selections_desc starts with the main selection, selections is in
            # position order (measured): the positions are sorted by line (one
            # selection per line).
            BEGIN {
                n = split(descs, D, " ")
                for (i = 2; i <= n; i++)
                    for (j = i; j > 1 && D[j] + 0 < D[j - 1] + 0; j--) { t = D[j]; D[j] = D[j - 1]; D[j - 1] = t }
            }
            {
                c = $0; sub(/^.*\[/, "", c); sub(/\]$/, "", c)          # "2/4" or "50%"
                if (c ~ /%$/) { done = c + 0; total = 100; label = pctf(c + 0) }
                else { split(c, q, "/"); done = q[1] + 0; total = q[2] + 0; label = done "/" total }
                if (total == 0) next
                if (done > total) done = total
                p = pct(done, total)
                f = p >= 100 ? "OrgProgressDone" : p >= 75 ? "OrgProgressHigh" : p >= 25 ? "OrgProgressMid" : "OrgProgressLow"
                b = bar(done, total, 10); full = b; gsub(/░/, "", full); empty = b; gsub(/█/, "", empty)
                split(D[NR], P, /[.,]/)                                     # line.column,line.column (bytes)
                r = r " " kq(P[3] "." (P[4] - length(c) - 1) "," P[3] "." P[4] \
                             "|{" f "}" full "{OrgProgressEmpty}" empty "{" f "} " label)
            }
            END { if (r != "") print "set-option buffer celorga_cookie_bars %val{timestamp}" r }'
        }
    } }
}
