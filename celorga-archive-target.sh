#!/bin/sh
# celorga-archive-target.sh FILE
#
# Prints the path of the file the subtrees of FILE are archived to (Emacs
# org-archive-location). With "#+ARCHIVE: archive/%s_archive::" in the file:
# %s = the file name, the path is relative to the directory of the file
# (~ and absolute paths work), what follows "::" (the target heading) is
# ignored -- celorga writes to the top level of the archive file. Without
# the line, or with an empty file part, the default FILE_archive (the
# default of Emacs and celorga).
# WORKAROUND (docs/celorga-issues.md: C8): celorga does not read #+ARCHIVE.
set -eu

file=$1
dir=$(cd "$(dirname "$file")" && pwd)
name=$(basename "$file")
loc=$(sed -n 's/^#+[Aa][Rr][Cc][Hh][Ii][Vv][Ee]:[[:blank:]]*//p' "$file" 2>/dev/null | head -n 1)
loc=${loc%%::*}
loc=$(printf '%s' "$loc" | sed 's/[[:blank:]]*$//')
[ -n "$loc" ] || loc=%s_archive
# %s -> the file name (it may contain / or &: the shell, not sed)
out=
while :; do
    case $loc in
        *%s*) out=$out${loc%%\%s*}$name; loc=${loc#*%s} ;;
        *) out=$out$loc; break ;;
    esac
done
case $out in
    "~"/*) out=$HOME/${out#"~/"} ;;
    /*) ;;
    *) out=$dir/$out ;;
esac
printf '%s\n' "$out"
