#!/bin/sh
# celorga-repeat.sh: repeating tasks (the rules of the Grove phone app, close
# to Emacs org-auto-repeat-maybe), events, and putting back the time /
# repeater / warning that plan set drops.
# Today 2026-10-01 Thu, time 10:00. Day names come from date(1).
. "$(dirname "$0")/lib.sh"
S=$PLUGIN/celorga-repeat.sh
export CELORGA_NOW=10:00
day() { LC_ALL=C date -d "$1" '+%Y-%m-%d %a'; }
NOW='[2026-10-01 Thu 10:00]'
LR=":PROPERTIES:\n:LAST_REPEAT: $NOW\n:END:"
ST="- State \"DONE\"       from \"TODO\"       $NOW"
LB=":LOGBOOK:\n$ST\n:END:"

# repeat NAME INPUT EXPECTED [OLD NEW]: the file after done
repeat() {
    printf '%b' "$2" > "$TMP/a.org"
    "$S" done "$TMP/a.org" 1 "${4:-TODO}" "${5:-DONE}" > "$TMP/msg" 2>&1 || :
    eq "$1" "$(printf '%b' "$3")" "$(cat "$TMP/a.org")"
}

repeat "+1d: once (may stay in the past)" \
    "* DONE Workout\nSCHEDULED: <2026-09-28 Mon 07:30 +1d>\nCLOSED: <2026-10-01 Thu 10:00>\n" \
    "* TODO Workout\nSCHEDULED: <$(day 2026-09-29) 07:30 +1d>\n$LR\n$LB"
repeat "++1d: until past today" \
    "* DONE Workout\nSCHEDULED: <2026-09-28 Mon ++1d>\n" \
    "* TODO Workout\nSCHEDULED: <$(day 2026-10-02) ++1d>\n$LR\n$LB"
repeat "++1d with a time: ignores the time, the first repeat after today (Grove)" \
    "* DONE Workout\nSCHEDULED: <2026-09-28 Mon 20:00 ++1d>\n" \
    "* TODO Workout\nSCHEDULED: <$(day 2026-10-02) 20:00 ++1d>\n$LR\n$LB"
repeat ".+2d: from today" \
    "* DONE Water\nSCHEDULED: <2026-09-20 Sun .+2d>\n" \
    "* TODO Water\nSCHEDULED: <$(day 2026-10-03) .+2d>\n$LR\n$LB"
repeat "+1w" \
    "* DONE Report\nSCHEDULED: <2026-09-28 Mon +1w>\n" \
    "* TODO Report\nSCHEDULED: <$(day 2026-10-05) +1w>\n$LR\n$LB"
repeat "+1m: sticks to the month end (Jan 31 -> Feb 28, Grove)" \
    "* DONE Rent\nDEADLINE: <2026-01-31 Sat +1m>\n" \
    "* TODO Rent\nDEADLINE: <$(day 2026-02-28) +1m>\n$LR\n$LB"
repeat "+1y: leap day to Feb 28" \
    "* DONE Yearly\nSCHEDULED: <2028-02-29 Tue +1y>\n" \
    "* TODO Yearly\nSCHEDULED: <$(day 2029-02-28) +1y>\n$LR\n$LB"
repeat "+1m: from the 31st to a month of 30" \
    "* DONE Bill\nDEADLINE: <2026-03-31 Tue +1m>\n" \
    "* TODO Bill\nDEADLINE: <$(day 2026-04-30) +1m>\n$LR\n$LB"
repeat "+2h: past midnight" \
    "* DONE Pill\nSCHEDULED: <2026-10-01 Thu 23:00 +2h>\n" \
    "* TODO Pill\nSCHEDULED: <$(day 2026-10-02) 01:00 +2h>\n$LR\n$LB"
repeat "+2h without a time: the date stays (no time to move)" \
    "* DONE Pill\nSCHEDULED: <2026-10-01 Thu +2h>\n" \
    "* TODO Pill\nSCHEDULED: <2026-10-01 Thu +2h>\n$LR\n$LB"
repeat "range, habit and warning stay" \
    "* DONE Café run\nSCHEDULED: <2026-09-30 Wed 09:00-10:00 .+1d/3d -1d>\n" \
    "* TODO Café run\nSCHEDULED: <$(day 2026-10-02) 09:00-10:00 .+1d/3d -1d>\n$LR\n$LB"
repeat "SCHEDULED and DEADLINE on one line" \
    "* DONE Both\nDEADLINE: <2026-10-05 Mon +1w> SCHEDULED: <2026-09-30 Wed +1d>\n" \
    "* TODO Both\nDEADLINE: <$(day 2026-10-12) +1w> SCHEDULED: <$(day 2026-10-01) +1d>\n$LR\n$LB"
repeat "a stamp without a repeater stays as it is" \
    "* DONE Mixed\nDEADLINE: <2026-10-10 Sat> SCHEDULED: <2026-09-30 Wed +1d>\n" \
    "* TODO Mixed\nDEADLINE: <2026-10-10 Sat> SCHEDULED: <$(day 2026-10-01) +1d>\n$LR\n$LB"
repeat "Emacs format: CLOSED on the same line" \
    "* DONE Workout\nCLOSED: [2026-10-01 Thu 09:00] SCHEDULED: <2026-09-30 Wed +1d>\nbody\n" \
    "* TODO Workout\nSCHEDULED: <$(day 2026-10-01) +1d>\n$LR\n$LB\nbody"
repeat "existing drawers: LAST_REPEAT changes, the state goes on top" \
    "* DONE Workout\nSCHEDULED: <2026-09-30 Wed +1d>\n:PROPERTIES:\n:ID: a1\n:LAST_REPEAT: [2026-09-29 Tue 08:00]\n:END:\n:LOGBOOK:\n- Note taken on <2026-09-29 Tue 08:00> \\\\\\\\\n  note\n:END:\nbody\n" \
    "* TODO Workout\nSCHEDULED: <$(day 2026-10-01) +1d>\n:PROPERTIES:\n:ID: a1\n:LAST_REPEAT: $NOW\n:END:\n:LOGBOOK:\n$ST\n- Note taken on <2026-09-29 Tue 08:00> \\\\\\\\\n  note\n:END:\nbody"
repeat "LOGBOOK first, no PROPERTIES: PROPERTIES first among the drawers" \
    "* DONE Workout\nSCHEDULED: <2026-09-30 Wed +1d>\n:LOGBOOK:\n- old\n:END:\n" \
    "* TODO Workout\nSCHEDULED: <$(day 2026-10-01) +1d>\n$LR\n:LOGBOOK:\n$ST\n- old\n:END:"
repeat "separate stamp line: the drawers go below it (Grove)" \
    "* DONE Workout\nSCHEDULED: <2026-09-30 Wed +1d>\n<2026-10-05 Mon>\nbody\n" \
    "* TODO Workout\nSCHEDULED: <$(day 2026-10-01) +1d>\n<2026-10-05 Mon>\n$LR\n$LB\nbody"
repeat "CANCELED repeats too" \
    "* CANCELED Workout\nSCHEDULED: <2026-09-30 Wed +1d>\n" \
    "* TODO Workout\nSCHEDULED: <$(day 2026-10-01) +1d>\n$LR\n:LOGBOOK:\n- State \"CANCELED\"   from \"TODO\"       $NOW\n:END:" TODO CANCELED
repeat "finished from IN_PROGRESS: the keyword stays (Grove)" \
    "* DONE Workout\nSCHEDULED: <2026-09-30 Wed +1d>\n" \
    "* IN_PROGRESS Workout\nSCHEDULED: <$(day 2026-10-01) +1d>\n$LR\n:LOGBOOK:\n- State \"DONE\"       from \"IN_PROGRESS\" $NOW\n:END:" IN_PROGRESS DONE
repeat "the drawers of a subheading stay apart" \
    "* DONE Parent\nSCHEDULED: <2026-09-30 Wed +1d>\n** TODO Child\n:LOGBOOK:\n- old\n:END:\n" \
    "* TODO Parent\nSCHEDULED: <$(day 2026-10-01) +1d>\n$LR\n$LB\n** TODO Child\n:LOGBOOK:\n- old\n:END:"
repeat "indented planning: new drawers indented too" \
    "** DONE Child\n   SCHEDULED: <2026-09-30 Wed +1d>\n" \
    "** TODO Child\n   SCHEDULED: <$(day 2026-10-01) +1d>\n   :PROPERTIES:\n   :LAST_REPEAT: $NOW\n   :END:\n   :LOGBOOK:\n   $ST\n   :END:"
repeat "no repeater: untouched" \
    "* DONE Once\nSCHEDULED: <2026-09-30 Wed>\nCLOSED: <2026-10-01 Thu 10:00>\n" \
    "* DONE Once\nSCHEDULED: <2026-09-30 Wed>\nCLOSED: <2026-10-01 Thu 10:00>"
repeat "heading not finished: untouched" \
    "* TODO Workout\nSCHEDULED: <2026-09-30 Wed +1d>\n" \
    "* TODO Workout\nSCHEDULED: <2026-09-30 Wed +1d>"
repeat "DONEX is no keyword" \
    "* DONEX Workout\nSCHEDULED: <2026-09-30 Wed +1d>\n" \
    "* DONEX Workout\nSCHEDULED: <2026-09-30 Wed +1d>"

# event: a heading without a keyword (an event in Grove) -- only the date moves
event() {
    printf '%b' "$2" > "$TMP/a.org"
    "$S" event "$TMP/a.org" 1 > /dev/null 2>&1 || :
    eq "$1" "$(printf '%b' "$3")" "$(cat "$TMP/a.org")"
}
event "event: SCHEDULED, nothing else changes" \
    "* Trash\nSCHEDULED: <2026-09-29 Tue +1w>\n:LOGBOOK:\n- old\n:END:\n" \
    "* Trash\nSCHEDULED: <$(day 2026-10-06) +1w>\n:LOGBOOK:\n- old\n:END:"
event "event: separate stamp line" \
    "* Trash\n<2026-09-29 Tue 19:00 +1w>\nbody\n" \
    "* Trash\n<$(day 2026-10-06) 19:00 +1w>\nbody"
event "event: the stamp after the drawers (older layout)" \
    "* Trash\n:PROPERTIES:\n:ID: a\n:END:\n<2026-09-29 Tue +1w>\n" \
    "* Trash\n:PROPERTIES:\n:ID: a\n:END:\n<$(day 2026-10-06) +1w>"
event "event: on a line of two stamps only the repeating one" \
    "* Trash\n<2026-09-29 Tue +1w> <2026-10-20 Tue>\n" \
    "* Trash\n<$(day 2026-10-06) +1w> <2026-10-20 Tue>"
event "event: a stamp in the text is untouched" \
    "* Trash\nnote <2026-09-29 Tue +1w> in the text\n" \
    "* Trash\nnote <2026-09-29 Tue +1w> in the text"
printf '* Meeting\n<2026-10-05 Mon 10:00>\n' > "$TMP/a.org"
"$S" event "$TMP/a.org" 1 > /dev/null && rc=0 || rc=$?
eq "event: no repeater, exit 3" 3 "$rc"

printf '* DONE Workout\nSCHEDULED: <2026-09-30 Wed +1d>\n' > "$TMP/a.org"
"$S" done "$TMP/a.org" 1 TODO DONE > "$TMP/msg"; rc=$?
eq "message: the new planning" "0 SCHEDULED: <$(day 2026-10-01) +1d>" "$rc $(cat "$TMP/msg")"
printf '* DONE X\nSCHEDULED: <2026-09-30 Wed>\n' > "$TMP/a.org"
"$S" done "$TMP/a.org" 1 TODO DONE > /dev/null && rc=0 || rc=$?
eq "no repeater, exit 3" 3 "$rc"

# extras / restore (plan set drops the time, repeater and warning)
printf '* TODO A\nDEADLINE: <2026-10-15 Thu 09:00 +1m -3d> SCHEDULED: <2026-10-11 Sun>\n' > "$TMP/a.org"
eq "extras: stamp with extras"     " 09:00 +1m -3d" "$("$S" extras "$TMP/a.org" 1 deadline)"
eq "extras: stamp without extras"  "" "$("$S" extras "$TMP/a.org" 1 scheduled)"
printf '* TODO A\n' > "$TMP/a.org"
eq "extras: no stamp" "" "$("$S" extras "$TMP/a.org" 1 scheduled)"
printf '* TODO A\nSCHEDULED: <2026-10-14 Wed>\n' > "$TMP/a.org"
"$S" restore "$TMP/a.org" 1 scheduled " 07:30 +1d" || :
eq "restore" "$(printf '* TODO A\nSCHEDULED: <2026-10-14 Wed 07:30 +1d>')" "$(cat "$TMP/a.org")"
"$S" restore "$TMP/a.org" 1 scheduled " 08:00" || :
eq "restore: untouched when extras exist" "$(printf '* TODO A\nSCHEDULED: <2026-10-14 Wed 07:30 +1d>')" "$(cat "$TMP/a.org")"

# end to end with celorga: mark DONE, then advance
printf '* TODO Workout\nSCHEDULED: <2026-09-30 Wed 07:30 +1d>\n' > "$TMP/a.org"
celorga todo set --status done --file "$TMP/a.org" --pos 1 --apply > /dev/null 2>&1
"$S" done "$TMP/a.org" 1 TODO DONE > /dev/null || :
eq "with celorga: DONE -> advanced" \
    "$(printf '* TODO Workout\nSCHEDULED: <%s 07:30 +1d>\n%b\n%b' "$(day 2026-10-01)" "$LR" "$LB")" "$(cat "$TMP/a.org")"
# with celorga: plan set drops the extras, restore puts them back
printf '* TODO Workout\nSCHEDULED: <2026-09-30 Wed 07:30 +1d>\n' > "$TMP/a.org"
x=$("$S" extras "$TMP/a.org" 1 scheduled)
celorga plan set --kind scheduled --date 2026-10-14 --file "$TMP/a.org" --pos 1 --apply > /dev/null 2>&1
"$S" restore "$TMP/a.org" 1 scheduled "$x" || :
eq "with celorga: plan set + restore" "$(printf '* TODO Workout\nSCHEDULED: <2026-10-14 Wed 07:30 +1d>')" "$(cat "$TMP/a.org")"

# Errors in the language of CELORGA_LANG
printf 'preface\n' > "$TMP/a.org"
eq "no heading: en" "no heading" "$("$S" done "$TMP/a.org" 1 TODO DONE 2>&1)"
eq "no heading: tr" "başlık yok" "$(CELORGA_LANG=tr "$S" done "$TMP/a.org" 1 TODO DONE 2>&1)"
eq "no file: tr" "dosya yok: /no/file" "$(CELORGA_LANG=tr "$S" done /no/file 1 TODO DONE 2>&1)"

finish
