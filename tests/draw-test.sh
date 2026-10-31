#!/bin/sh
# celorga-draw.awk: progress bar and percentage (the color class comes from the percentage).
. "$(dirname "$0")/lib.sh"

# calc EXPR [LANG] -> the value awk computes with celorga-draw.awk (and the catalog of LANG)
calc() {
    awk -v catdef="$PLUGIN/lang/en.tsv" -v catf="$PLUGIN/lang/${2:-en}.tsv" \
        "$(cat "$PLUGIN/celorga-draw.awk")"' BEGIN { print '"$1"' }'
}

eq "percentage rounds like the cookie"  "67 13 50 0" "$(calc 'pct(2, 3), pct(1, 8), pct(1, 2), pct(0, 4)')"
eq "unfinished work is never 100"       "99 100"     "$(calc 'pct(199, 200), pct(4, 4)')"
eq "effort overrun goes past 100"       "167"        "$(calc 'pct(50, 30)')"
eq "total 0"                            "0"          "$(calc 'pct(0, 0)')"
eq "bar half"    "█████░░░░░" "$(calc 'bar(1, 2, 10)')"
eq "bar empty"   "░░░░░░░░░░" "$(calc 'bar(0, 3, 10)')"
eq "the bar of unfinished work is never full" "█████████░" "$(calc 'bar(39, 40, 10)')"
eq "bar full"    "██████████" "$(calc 'bar(3, 3, 10)')"
eq "an overrun bar does not overflow" "██████████" "$(calc 'bar(50, 30, 10)')"
eq "percentage text: en"  "50%"  "$(calc 'pctf(50)')"
eq "percentage text: tr"  "%50"  "$(calc 'pctf(50)' tr)"
eq "catalog text: tr"     "Ajanda" "$(calc 'tx("ag_title")' tr)"
eq "missing language falls back to en" "Agenda" "$(calc 'tx("ag_title")' xx)"

finish
