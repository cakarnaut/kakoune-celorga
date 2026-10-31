#!/bin/sh
# celorga-effort.sh INPUT -> effort "H:MM" (the Emacs :Effort: format); error: exit 1
# Accepted: 1:30 | 90 | 90m | 90dk | 2h | 2s | 2sa | 1.5h | 1,5s | 1h30 | 1h30m | 1s30dk
# (Turkish units too: s, sa, saat = hours; dk = minutes). Errors in CELORGA_LANG.
here=$(dirname "$0")
. "$here/celorga-lang.sh"
in=$(printf '%s' "$1" | tr 'A-Z,' 'a-z.' | tr -d ' ')
awk -v s="$in" 'BEGIN {
    if (s ~ /^[0-9]+:[0-5][0-9]$/) { split(s, a, ":"); t = a[1] * 60 + a[2] }
    else if (s ~ /^[0-9]+(m|dk|min)?$/) t = s + 0
    else if (s ~ /^[0-9]+([.][0-9]+)?(h|s|sa|saat)$/) t = (s + 0) * 60
    else if (s ~ /^[0-9]+(h|sa|s)[0-9]+(m|dk|min)?$/) {
        match(s, /^[0-9]+/); h = substr(s, 1, RLENGTH); r = substr(s, RLENGTH + 1)
        sub(/^(h|sa|s)/, "", r); t = h * 60 + r
    }
    else exit 4
    t = int(t + 0.5)
    if (t <= 0) exit 5
    printf "%d:%02d\n", int(t / 60), t % 60
}' && exit 0
case $? in
    4) die effort_unknown "$in" ;;
    5) die effort_zero ;;
    *) exit 1 ;;
esac
