#!/bin/sh
# celorga-date.sh: Emacs style date input, English and Turkish words.
# Today = 2026-10-01 (Thursday).
. "$(dirname "$0")/lib.sh"
S=$PLUGIN/celorga-date.sh

d() { eq "[$1]" "$2" "$("$S" "$1" 2>/dev/null || echo ERROR)"; }

d ""            2026-10-01
d "."           2026-10-01
d "today"       2026-10-01
d "bugün"       2026-10-01
d "tomorrow"    2026-10-02
d "yarın"       2026-10-02
d "yesterday"   2026-09-30
d "dün"         2026-09-30
d "+3"          2026-10-04
d "-2"          2026-09-29
d "+2w"         2026-10-15
d "+1h"         2026-10-08
d "+1m"         2026-11-01
d "+1a"         2026-11-01
d "+1y"         2027-10-01
d "fri"         2026-10-02
d "Friday"      2026-10-02
d "cum"         2026-10-02
d "Cuma"        2026-10-02
d "thu"         2026-10-01
d "per"         2026-10-01
d "mon"         2026-10-05
d "pzt"         2026-10-05
d "çar"         2026-10-07
d "2026-10-20"  2026-10-20
d "10-09"       2026-10-09
d "09-15"       2027-09-15
d "9"           2026-10-09
d "1"           2026-10-01
d "31"          2026-10-31
d "+1 10:00"    "2026-10-02 10:00"
d "fri 9:30"    "2026-10-02 09:30"
d "25:00"       ERROR
d "abc"         ERROR
d "2026-13-40"  ERROR
d "+3x"         ERROR

eq "preview"             "Friday 2 October 2026 09:30 · tomorrow" "$("$S" "fri 9:30" preview)"
eq "preview, past"       "Tuesday 29 September 2026 · 2 days ago" "$("$S" "-2" preview)"
eq "preview: tr"         "Cuma 2 Ekim 2026 09:30 · yarın" "$(CELORGA_LANG=tr "$S" "cum 9:30" preview)"
eq "preview, past: tr"   "Salı 29 Eylül 2026 · 2 gün önce" "$(CELORGA_LANG=tr "$S" "-2" preview)"
eq "error"               "invalid time: 25:00" "$("$S" "25:00" 2>&1)"
eq "error: tr"           "geçersiz saat: 25:00" "$(CELORGA_LANG=tr "$S" "25:00" 2>&1)"

finish
