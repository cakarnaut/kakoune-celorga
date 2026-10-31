#!/bin/sh
# celorga-structure.sh: editing the heading structure (without Kakoune).
. "$(dirname "$0")/lib.sh"
S=$PLUGIN/celorga-structure.sh

# struct NAME OP LINE INPUT EXPECTED [CURSOR]
# With EXPECTED "ERROR" the script must fail (the buffer stays untouched).
struct() {
    printf '%b' "$4" > "$TMP/in"
    if pos=$("$S" "$2" "$3" "$TMP/in" "$TMP/out" 2>/dev/null); then
        got="$(cat "$TMP/out")
@ $pos"
    else
        got=ERROR
    fi
    if [ "$5" = ERROR ]; then want=ERROR; else want="$(printf '%b' "$5")
@ $6"; fi
    eq "$1" "$want" "$got"
}

T='* A\n** A1\ntext\n*** A1a\n** A2\n* B\n** B1\n'

struct "demote with the subtree"   demote 2 "$T" '* A\n*** A1\ntext\n**** A1a\n** A2\n* B\n** B1' "2 1"
struct "promote with the subtree"  promote 3 "$T" '* A\n* A1\ntext\n** A1a\n** A2\n* B\n** B1' "3 1"
struct "promote level 1: error"    promote 1 "$T" ERROR
struct "down: A1 <-> A2"           down 3 "$T" '* A\n** A2\n** A1\ntext\n*** A1a\n* B\n** B1' "4 1"
struct "up: A2 <-> A1"             up 5 "$T" '* A\n** A2\n** A1\ntext\n*** A1a\n* B\n** B1' "2 1"
struct "up from the first sibling: error" up 2 "$T" ERROR
struct "down from the last sibling: error" down 5 "$T" ERROR
struct "down: A <-> B (top level)" down 1 "$T" '* B\n** B1\n* A\n** A1\ntext\n*** A1a\n** A2' "3 1"
struct "up does not cross the parent (B1)" up 7 "$T" ERROR
struct "up: B <-> A (the sibling has deep children)" up 6 "$T" '* B\n** B1\n* A\n** A1\ntext\n*** A1a\n** A2' "1 1"
struct "line without a heading: error" demote 1 'preface\n* A\n' ERROR
struct "a lone * is no heading"    demote 2 '* A\n*\n' '** A\n*' "2 1"

struct "insert heading, at the end of the subtree" insert 3 "$T" '* A\n** A1\ntext\n*** A1a\n** \n** A2\n* B\n** B1' "5 4"
struct "insert on a TODO heading: TODO"  insert 1 '* DONE X\nbody\n* Y\n' '* DONE X\nbody\n* TODO \n* Y' "3 8"
struct "insert skips blank lines"        insert 1 '* X\nbody\n\n* Y\n' '* X\nbody\n* \n\n* Y' "3 3"
struct "insert item"                     insert 2 '* X\n- one\n- two\n' '* X\n- one\n- \n- two' "3 3"
struct "insert item with a checkbox"     insert 2 '* X\n- [X] one\n  continued\n- [ ] two\n' '* X\n- [X] one\n  continued\n- [ ] \n- [ ] two' "4 7"
struct "insert numbered item"            insert 2 '1. one\n2. two\n' '1. one\n2. two\n3. ' "3 4"
struct "insert indented * item"          insert 2 '* X\n  * child\n' '* X\n  * child\n  * ' "3 5"
struct "insert in the preface"           insert 1 'preface\n' 'preface\n* ' "2 3"

# Errors in the language of CELORGA_LANG (exit 2, the message on stderr)
printf '%b' "$T" > "$TMP/in"
eq "error: en" "already at the top level" "$("$S" promote 1 "$TMP/in" "$TMP/out" 2>&1)"
eq "error: tr" "zaten en üst seviye" "$(CELORGA_LANG=tr "$S" promote 1 "$TMP/in" "$TMP/out" 2>&1)"
eq "error with an argument: tr" "bilinmeyen işlem: nope" "$(CELORGA_LANG=tr "$S" nope 1 "$TMP/in" "$TMP/out" 2>&1)"
"$S" promote 1 "$TMP/in" "$TMP/out" 2>/dev/null; eq "error: exit 2" 2 "$?"

finish
