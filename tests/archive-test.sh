#!/bin/sh
# celorga-archive-target.sh: the archive target (Emacs org-archive-location, #+ARCHIVE).
. "$(dirname "$0")/lib.sh"
S=$PLUGIN/celorga-archive-target.sh
D=$TMP/agenda
mkdir -p "$D"

# target NAME CONTENT EXPECTED [FILE_NAME]
target() {
    printf '%b' "$2" > "$D/${4:-work.org}"
    eq "$1" "$3" "$("$S" "$D/${4:-work.org}")"
}
target "no line: FILE_archive"        "* A\n"                                    "$D/work.org_archive"
target "subdirectory"                 "#+ARCHIVE: archive/%s_archive::\n* A\n"   "$D/archive/work.org_archive"
target "lower case, heading part"     "#+archive: old/%s.old::* Old ones\n"      "$D/old/work.org.old"
target "~ home directory"             "#+ARCHIVE: ~/backup/%s::\n"               "$HOME/backup/work.org"
target "absolute path"                "#+ARCHIVE: /tmp/x/%s_done::\n"            "/tmp/x/work.org_done"
target "heading only (same file): the default" "#+ARCHIVE: ::* Archive\n"       "$D/work.org_archive"
target "& in the name and %s twice"   "#+ARCHIVE: a/%s-%s::\n"                   "$D/a/x&y.org-x&y.org" "x&y.org"
target "the first line wins"          "#+ARCHIVE: one/%s::\n#+ARCHIVE: two/%s::\n" "$D/one/work.org"

# with celorga: once the directory exists and --archive-file is given, it writes there
printf '#+ARCHIVE: archive/%%s_archive::\n* DONE Old\n* TODO Left\n' > "$D/work.org"
t=$("$S" "$D/work.org"); mkdir -p "$(dirname "$t")"
celorga archive --file "$D/work.org" --pos 2 --archive-file "$t" --apply > /dev/null 2>&1
eq "celorga: in the archive"   "* DONE Old" "$(grep '^\*' "$t")"
eq "celorga: in the source"    "$(printf '#+ARCHIVE: archive/%%s_archive::\n* TODO Left')" "$(cat "$D/work.org")"

finish
