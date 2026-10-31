#!/bin/sh
# The message catalogs (lang/*.tsv): well formed, complete, in step with the code.
. "$(dirname "$0")/lib.sh"
code=$(ls ./*.kak ./*.sh ./*.awk)

for l in en tr; do
    eq "$l: key<TAB>text lines" "" \
        "$(grep -v '^#' lang/$l.tsv | awk -F '\t' 'NF != 2 || $1 !~ /^[a-z][a-z0-9_]*$/ { print FNR ": " $0 }')"
    eq "$l: no duplicate keys" "" "$(grep -v '^#' lang/$l.tsv | cut -f1 | sort | uniq -d)"
done
eq "tr: the keys of en, in the same order" \
    "$(grep -v '^#' lang/en.tsv | cut -f1)" "$(grep -v '^#' lang/tr.tsv | cut -f1)"

# The shell reads every text as a printf format (t, die): only %s, %d and %%,
# the same arguments in the same order in every language.
eq "printf formats match" "" "$(awk -F '\t' '
    function spec(s,    r, c) {
        r = ""
        while (match(s, /%./)) {
            c = substr(s, RSTART + 1, 1)
            if (c == "s" || c == "d") r = r c; else if (c != "%") r = r "?"
            s = substr(s, RSTART + 2)
        }
        return r
    }
    /^#/ { next }
    FNR == NR { E[$1] = spec($2); if (index(E[$1], "?")) print "en: " $1; next }
    E[$1] != spec($2) || index(spec($2), "?") { print FILENAME ": " $1 }' lang/en.tsv lang/tr.tsv)"

# Every key the code uses exists: %opt{celorga_t_KEY}, $kak_opt_celorga_t_KEY,
# tx("KEY") (also in a ?: inside tx), t KEY, die KEY, awk die("KEY").
# celorga_t_date_%arg{1} is built at run time (checked below).
# shellcheck disable=SC2086
eq "keys used by the code exist" "" "$(awk '
    FNR == NR { if ($0 !~ /^#/) { split($0, f, "\t"); K[f[1]] = 1 } next }
    function use(k) { if (!(k in K) && !((FILENAME, k) in seen)) { seen[FILENAME, k] = 1; print FILENAME ": " k } }
    /^[ \t]*#/ { next }                        # comments are not code
    {
        s = $0
        while (match(s, /celorga_t_[a-z0-9_]*[a-z0-9]/)) {
            if (substr(s, RSTART + RLENGTH, 1) != "_") use(substr(s, RSTART + 10, RLENGTH - 10))
            s = substr(s, RSTART + RLENGTH)
        }
        s = $0
        while (match(s, /tx\([^)]*\)/)) {
            a = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
            while (match(a, /"[a-z][a-z0-9_]*"/)) { use(substr(a, RSTART + 1, RLENGTH - 2)); a = substr(a, RSTART + RLENGTH) }
        }
        s = $0
        while (match(s, /(^|[ \t;|&{]|\$\()(t|die)[ \t]+[a-z][a-z0-9_]*/)) {
            a = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
            if (FILENAME ~ /\.sh$/ && (FILENAME !~ /celorga-lang\.sh$/)) { sub(/^.*(t|die)[ \t]+/, "", a); use(a) }
        }
        s = $0
        while (match(s, /die\("[a-z0-9_]+"/)) { use(substr(s, RSTART + 5, RLENGTH - 6)); s = substr(s, RSTART + RLENGTH) }
    }' lang/en.tsv $code)"

# The prompt titles: celorga-date-prompt KIND reads date_KIND.
kinds=$(grep -o 'celorga-date-prompt [a-z]*' celorga-keys.kak | cut -d' ' -f2 | sort -u)
eq "date prompt kinds" "active deadline inactive scheduled" "$(echo $kinds)"
for k in $kinds; do
    eq "date_$k exists" "date_$k" "$(cut -f1 lang/en.tsv | grep -x "date_$k")"
done

# And every key is used somewhere (no leftovers).
# shellcheck disable=SC2086
eq "no unused keys" "" "$(grep -v '^#' lang/en.tsv | cut -f1 | while read -r k; do
    case $k in date_scheduled | date_deadline | date_active | date_inactive) continue ;; esac
    grep -qE "(celorga_t_|\"|\<)$k\>" $code || echo "$k"
done)"

finish
