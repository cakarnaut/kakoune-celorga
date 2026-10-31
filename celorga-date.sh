#!/bin/sh
# celorga-date.sh INPUT [preview]
#
# Resolves the common forms of Emacs' date prompt (org-read-date).
#   stdout: "YYYY-MM-DD" or "YYYY-MM-DD HH:MM"; error: exit 1 + stderr
#   preview: a readable line ("Friday 2 October 2026 · tomorrow"), in
#            CELORGA_LANG (celorga-lang.sh)
# Accepted (like Emacs, the future is preferred); English and Turkish words:
#   (empty) . today bugün | tomorrow yarın | yesterday dün
#   +3 -2 +2w +1m +1y     days; w/h weeks, m/a months, y years (d/g days)
#   fri friday cum cuma   the first such day from today on (today included)
#   2026-10-09            a full date
#   10-09                 this year; next year if already past
#   9                     the 9th of this month; next month if already past
#   ... 10:00             a time at the end
#   anything else goes to GNU date -d ("next monday")
# CELORGA_TODAY: a fixed "today" for the tests.
set -eu

here=$(dirname "$0")
. "$here/celorga-lang.sh"
in=$(printf '%s' "${1:-}" | sed 's/.*/\L&/; s/^[[:space:]]*//; s/[[:space:]]*$//')
mode=${2:-}
today=${CELORGA_TODAY:-$(date +%F)}

day() { date -d "$1" +%F; }                 # day "2026-10-01 +3 day"
num() { printf '%s' "$1" | tr -d -; }       # 2026-10-01 -> 20261001 (to compare)
weekday() {                                 # 1 = Monday ... 7 = Sunday
    case $1 in
        mon | monday | pzt | pazartesi) echo 1 ;;
        tue | tuesday | sal | salı | sali) echo 2 ;;
        wed | wednesday | çar | car | çarşamba | carsamba) echo 3 ;;
        thu | thursday | per | perşembe | persembe) echo 4 ;;
        fri | friday | cum | cuma) echo 5 ;;
        sat | saturday | cmt | cumartesi) echo 6 ;;
        sun | sunday | paz | pazar) echo 7 ;;
        *) return 1 ;;
    esac
}

time=
last=${in##* }
case $last in
    [0-9]:[0-5][0-9] | [01][0-9]:[0-5][0-9] | 2[0-3]:[0-5][0-9])
        h=${last%%:*}
        [ ${#h} = 2 ] || h=0$h
        time=$h:${last#*:}
        [ "$in" = "$last" ] && in= || in=${in% *}
        ;;
    *:*) die date_bad_time "$last" ;;
esac

case $in in
    '' | . | today | bugün | bugun) r=$today ;;
    tomorrow | yarın | yarin) r=$(day "$today +1 day") ;;
    yesterday | dün | dun) r=$(day "$today -1 day") ;;
    [+-][0-9]*)
        n=${in%[dgwhmay]}
        case $n in [+-]*[!0-9]*) die date_unknown "$1" ;; esac
        case ${in#"$n"} in
            '' | d | g) unit=day ;;
            w | h) unit=week ;;
            m | a) unit=month ;;
            y) unit=year ;;
        esac
        r=$(day "$today $n $unit")
        ;;
    [0-9][0-9][0-9][0-9]-*)
        r=$(day "$in" 2>/dev/null) || die date_bad_date "$in"
        ;;
    [0-9]-[0-9] | [0-9]-[0-9][0-9] | [0-9][0-9]-[0-9] | [0-9][0-9]-[0-9][0-9])
        y=${today%%-*}
        r=$(day "$y-$in" 2>/dev/null) || die date_bad_date "$in"
        [ "$(num "$r")" -ge "$(num "$today")" ] || r=$(day "$((y + 1))-$in")
        ;;
    [0-9] | [0-9][0-9])
        [ "$in" -ge 1 ] && [ "$in" -le 31 ] || die date_bad_day "$in"
        ym=${today%-*}
        if ! r=$(day "$ym-$in" 2>/dev/null) || [ "$(num "$r")" -lt "$(num "$today")" ]; then
            ym=$(date -d "$ym-01 +1 month" +%Y-%m)
            r=$(day "$ym-$in" 2>/dev/null) || die date_no_day_next_month "$in"
        fi
        ;;
    *)
        if w=$(weekday "$in"); then
            # GNU date ignores a weekday given together with a date; by hand.
            r=$(day "$today +$(( (w - $(date -d "$today" +%u) + 7) % 7 )) day")
        else
            r=$(LC_TIME=C date -d "$in" +%F 2>/dev/null) || die date_unknown "$1"
        fi
        ;;
esac

if [ "$mode" = preview ]; then
    rel=$(( ($(date -d "$r 12:00" +%s) - $(date -d "$today 12:00" +%s)) / 86400 ))
    case $rel in
        0) when=$(t date_today) ;;
        1) when=$(t date_tomorrow) ;;
        -1) when=$(t date_yesterday) ;;
        -*) when=$(t date_days_ago "${rel#-}") ;;
        *) when=$(t date_days_later "$rel") ;;
    esac
    printf '%s%s · %s\n' "$(ldate "$r" '+%A %-d %B %Y')" "${time:+ $time}" "$when"
else
    printf '%s%s\n' "$r" "${time:+ $time}"
fi
