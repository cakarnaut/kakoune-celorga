#!/bin/sh
# celorga-effort.sh: effort input -> H:MM (English and Turkish units)
. "$(dirname "$0")/lib.sh"
effort() { eq "[$1]" "$2" "$("$PLUGIN/celorga-effort.sh" "$1" 2>/dev/null || echo ERROR)"; }
effort "1:30"   1:30
effort "0:45"   0:45
effort "90"     1:30
effort "90m"    1:30
effort "45dk"   0:45
effort "2h"     2:00
effort "2s"     2:00
effort "2 saat" 2:00
effort "1.5h"   1:30
effort "1,5s"   1:30
effort "1h30"   1:30
effort "1h30m"  1:30
effort "1s30dk" 1:30
effort "2H"     2:00
effort ""       ERROR
effort "0"      ERROR
effort "1:75"   ERROR
effort "abc"    ERROR

# error messages in the language of CELORGA_LANG
eq "error: en" "could not understand: abc" "$("$PLUGIN/celorga-effort.sh" abc 2>&1)"
eq "error: tr" "anlaşılamadı: abc" "$(CELORGA_LANG=tr "$PLUGIN/celorga-effort.sh" abc 2>&1)"
eq "zero: tr"  "efor sıfır olamaz" "$(CELORGA_LANG=tr "$PLUGIN/celorga-effort.sh" 0 2>&1)"
finish
