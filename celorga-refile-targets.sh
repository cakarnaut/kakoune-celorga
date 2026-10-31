#!/bin/sh
# celorga-refile-targets.sh DIR CURRENT_FILE OUT
#
# Writes the refile targets to OUT, one per line:
#   DISPLAY <TAB> FILE <TAB> LINE
# DISPLAY like Doom: "file/Parent heading/Child heading" (up to 3 levels);
# LINE 0 = the file itself (to the end, as a top level heading). Targets:
# every org file under DIR + CURRENT_FILE (when outside DIR). A second
# heading with the same display gets " #LINE" at the end.
# Errors in CELORGA_LANG (celorga-lang.sh).
set -eu

here=$(dirname "$0")
. "$here/celorga-lang.sh"
dir=$(cd "$1" 2>/dev/null && pwd) || die err_no_dir "$1"
cur=$2
out=$3

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

celorga compile corpus --dir "$dir" --recursive --format json > "$tmp/a.json" 2>/dev/null ||
    die err_corpus_failed
set -- "$tmp/a.json"
case "$cur" in
    "$dir"/* | '') ;;
    *) celorga compile corpus --dir "$(dirname "$cur")" --file "$cur" --format json \
           > "$tmp/b.json" 2>/dev/null && set -- "$@" "$tmp/b.json" ;;
esac

for j in "$@"; do
    jq -r '.rootDir as $r | .nodes[] | select(.kind == "heading")
           | [($r + "/" + .file), (.sourceRange.startLine | tostring), (.level | tostring), .title]
           | @tsv' "$j"
done | sort -t "$(printf '\t')" -u -k1,1 -k2,2n |
awk -F '\t' -v dir="$dir" '
function put(disp, f, l) {
    if (disp in seen) disp = disp " #" l
    seen[disp] = 1
    print disp "\t" f "\t" l
}
{
    f = $1; lv = $3 + 0
    rel = index(f, dir "/") == 1 ? substr(f, length(dir) + 2) : f
    if (f != last) { put(rel, f, 0); last = f; delete path }
    path[lv] = $4
    for (k = lv + 1; k in path; k++) delete path[k]
    if (lv > 3) next
    p = rel
    for (k = 1; k <= lv; k++) if (k in path) p = p "/" path[k]
    put(p, f, $2)
}' > "$out"
