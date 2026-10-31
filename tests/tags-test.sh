#!/bin/sh
# celorga-tags.sh: Emacs tag inheritance (#+FILETAGS, ancestors, own). Needs the celorga CLI.
. "$(dirname "$0")/lib.sh"

cat > "$TMP/a.org" << 'ORG'
#+FILETAGS: :health:
* Sports :gym:
** TODO BJJ :bjj:
*** TODO Guard
** Running
* Work
** Report :gym:
ORG
printf '#+filetags: home cleaning\n* Kitchen :home:\n' > "$TMP/b.org"
printf '* Untagged\n** Child\n' > "$TMP/c.org"
celorga compile corpus --dir "$TMP" --recursive --format json > "$TMP/c.json" 2>/dev/null

# FILETAGS (both forms), inheritance over several levels, nothing leaks to a
# sibling, duplicates go away (Kitchen :home:), a file without tags
eq "inheritance" "$(printf 'a.org\t2\t:health:gym:\na.org\t3\t:health:gym:bjj:\na.org\t4\t:health:gym:bjj:\na.org\t5\t:health:gym:\na.org\t6\t:health:\na.org\t7\t:health:gym:\nb.org\t2\t:home:cleaning:\nc.org\t1\t\nc.org\t2\t')" \
    "$("$PLUGIN/celorga-tags.sh" "$TMP/c.json" | sed "s|^$TMP/||")"

finish
