#!/bin/sh
# celorga-refile-targets.sh: the list of refile targets, against tests/golden. Needs the celorga CLI.
. "$(dirname "$0")/lib.sh"
S=$PLUGIN/celorga-refile-targets.sh

"$S" "$FIX/org" "" "$TMP/out"
golden "directory targets" refile.txt "$(sed "s|$FIX/org|FIX|g" "$TMP/out")"
"$S" "$FIX/org/" "" "$TMP/out2"
eq "directory with a trailing /" "$(cat "$TMP/out")" "$(cat "$TMP/out2")"

# The current file outside the directory is a target too
printf '* Outside\n** Child\n' > "$TMP/out.org"
"$S" "$FIX/org" "$TMP/out.org" "$TMP/out3"
eq "file outside the directory" "$(printf '%s\t%s\t0\n%s\t%s\t1\n%s\t%s\t2' \
    "$TMP/out.org" "$TMP/out.org" "$TMP/out.org/Outside" "$TMP/out.org" "$TMP/out.org/Outside/Child" "$TMP/out.org")" \
    "$(grep "^$TMP" "$TMP/out3")"

# Two headings with the same path are told apart
mkdir "$TMP/d"; printf '* A\n* A\n' > "$TMP/d/x.org"
"$S" "$TMP/d" "" "$TMP/out4"
eq "repeated heading" "$(printf 'x.org\nx.org/A\nx.org/A #2')" "$(cut -f1 "$TMP/out4")"

# Errors in the language of CELORGA_LANG
eq "missing directory: en" "no such directory: /no/dir" "$("$S" /no/dir "" "$TMP/x" 2>&1)"
eq "missing directory: tr" "dizin yok: /no/dir" "$(CELORGA_LANG=tr "$S" /no/dir "" "$TMP/x" 2>&1)"

finish
