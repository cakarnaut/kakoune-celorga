# celorga-lang.sh -- sourced by the scripts (". "$here/celorga-lang.sh"").
#
# CELORGA_LANG (en | tr, default en) selects the message catalog, the same
# lang/<lang>.tsv the editor uses (celorga-i18n.kak):
#   CAT, CAT_EN       the chosen catalog and the English one (fallback)
#   t KEY [ARG...]    prints the text of KEY (a printf format, %s for ARG)
#   die KEY [ARG...]  the same on stderr, then exit 1
#   ldate DATE +FMT   date -d DATE +FMT with %A %a %B %b from the catalog
#                     (days, days_short, months, months_short), so the names
#                     do not depend on the installed locales
# Awk programs that include celorga-draw.awk get the catalog with
# -v catf="$CAT" -v catdef="$CAT_EN" and read it as tx("key").
CAT_EN=$here/lang/en.tsv
CAT=$here/lang/${CELORGA_LANG:-en}.tsv
[ -f "$CAT" ] || CAT=$CAT_EN

t() {
    _k=$1
    shift
    # shellcheck disable=SC2059
    printf "$(awk -F '\t' -v k="$_k" '$1 == k { print $2; exit }' "$CAT" "$CAT_EN")" "$@"
}
die() { t "$@" >&2; echo >&2; exit 1; }

ldate() {
    _n=$(LC_ALL=C date -d "$1" '+%u %m') || return
    _f=$(awk -F '\t' -v u="${_n% *}" -v m="${_n#* }" -v f="$2" '
        $1 ~ /^(days|days_short|months|months_short)$/ { N[$1] = $2 }   # the chosen catalog wins
        END {
            split(N["days"], A, " "); split(N["days_short"], a, " ")
            split(N["months"], B, " "); split(N["months_short"], b, " ")
            R["A"] = A[u]; R["a"] = a[u]; R["B"] = B[m + 0]; R["b"] = b[m + 0]
            while ((i = index(f, "%")) > 0) {
                c = substr(f, i + 1, 1)
                if (c in R) { v = R[c]; gsub(/%/, "%%", v) } else v = "%" c
                out = out substr(f, 1, i - 1) v
                f = substr(f, i + 2)
            }
            print out f
        }' "$CAT_EN" "$CAT")
    LC_ALL=C date -d "$1" "$_f"
}
