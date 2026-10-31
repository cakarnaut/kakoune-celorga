#!/bin/sh
# celorga-outline.sh: the outline (without Kakoune).
. "$(dirname "$0")/lib.sh"
S=$PLUGIN/celorga-outline.sh

# list NAME INPUT CURSOR DEPTH CLOSED EXPECTED_TEXT TARGETS SELECTION
list() {
    printf '%b' "$2" > "$TMP/in"
    cmds=$("$S" "$TMP/in" "$3" "$4" "$5" "$TMP/out")
    got="$(cat "$TMP/out")
targets: $(printf '%s\n' "$cmds" | sed -n 's/^set-option buffer celorga_outline_targets *//p')
selection: $(printf '%s\n' "$cmds" | sed -n 's/^set-option buffer celorga_outline_line //p')"
    eq "$1" "$(printf '%b' "$6")
targets: $7
selection: $8" "$got"
}

T='preface\n* A :t:\ntext\n** A1\n*** A1a\n** A2\n* TODO B\ntext\n'
H='* A :t:\n** A1\n*** A1a\n** A2\n* TODO B'

list "all"                         "$T" 1 0 ""  "$H" "2 4 5 6 7" 1
list "cursor in a body"            "$T" 3 0 ""  "$H" "2 4 5 6 7" 1
list "cursor on A1a"               "$T" 5 0 ""  "$H" "2 4 5 6 7" 3
list "cursor in the last body"     "$T" 8 0 ""  "$H" "2 4 5 6 7" 5
list "depth 1"                     "$T" 5 1 ""  '* A :t: …\n* TODO B' "2 7" 1
list "depth 2"                     "$T" 5 2 ""  '* A :t:\n** A1 …\n** A2\n* TODO B' "2 4 6 7" 2
list "A closed"                    "$T" 8 0 "2" '* A :t: …\n* TODO B' "2 7" 2
list "A1 closed"                   "$T" 1 0 "4" '* A :t:\n** A1 …\n** A2\n* TODO B' "2 4 6 7" 1
list "closed without children: no …" "$T" 1 0 "6" "$H" "2 4 5 6 7" 1
list "no headings"                 'text\n' 1 0 "" '(no headings)' "" 1
list "bold text is no heading"     '*bold* text\n* A\n' 1 0 "" '* A' "2" 1
CELORGA_LANG=tr \
list "no headings: tr"             'text\n' 1 0 "" '(başlık yok)' "" 1

finish
