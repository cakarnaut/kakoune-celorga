#!/bin/sh
# celorga-tags.sh CORPUS_JSON
#
# Computes the tag inheritance of Emacs (org-use-tag-inheritance t, the
# default). WORKAROUND (docs/celorga-issues.md: C4): celorga gives only the
# own tags of a heading in agenda/compile and ignores #+FILETAGS.
#
# Input: the output of "celorga compile corpus --format json" (a file).
# Output (stdout), per heading:  ABSOLUTE_FILE <TAB> LINE <TAB> :a:b:c:
#   Order as in Emacs: #+FILETAGS first, then those of the parent headings
#   (outside in), last the own tags of the heading; duplicates go away.
#   The third field is empty for headings without (inherited) tags.
#
# #+FILETAGS: takes both ":a:b:" and "a b" (like Emacs); several lines in
# a file are joined.
set -eu

corpus="$1"

jq -r '.rootDir as $r | .nodes[] | select(.kind == "heading")
       | [($r + "/" + .file), (.sourceRange.startLine | tostring), (.level | tostring),
          ((.tags // []) | join(":"))]
       | @tsv' "$corpus" \
| sort -t "$(printf '\t')" -k1,1 -k2,2n \
| awk -F '\t' '
function filetags(f,    line, t, i, n, a, out) {
    out = ""
    while ((getline line < f) > 0) {
        if (tolower(line) !~ /^[ \t]*#\+filetags:/) continue
        sub(/^[ \t]*#\+[A-Za-z]+:[ \t]*/, "", line)
        gsub(/[ \t]+/, ":", line)
        n = split(line, a, ":")
        for (i = 1; i <= n; i++) if (a[i] != "") out = out ":" a[i]
    }
    close(f)
    return out
}
function add(list, tags,    n, a, i) {
    n = split(tags, a, ":")
    for (i = 1; i <= n; i++) if (a[i] != "" && index(list ":", ":" a[i] ":") == 0) list = list ":" a[i]
    return list
}
{
    f = $1; ln = $2; lv = $3 + 0; own = $4
    if (f != last) { last = f; ft = filetags(f); delete anc }
    anc[lv] = own
    for (k = lv + 1; k in anc; k++) delete anc[k]
    eff = add("", ft)
    for (k = 1; k < lv; k++) if (k in anc) eff = add(eff, anc[k])
    eff = add(eff, own)
    print f "\t" ln "\t" (eff == "" ? "" : eff ":")
}'
