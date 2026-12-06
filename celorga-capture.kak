#===================================================
# celorga -- capture, archive, refile
#         (Emacs org-capture / org-archive-subtree / org-refile)
#
# Capture (<space> c t|n|j): line 1 is the heading ("* TODO " is ready), the
#   rest is the body; <a-ret> saves, :db! cancels. celorga capture writes the
#   entry (the CAPTURED stamp, and creates the file if needed). j: journal,
#   like Doom, into celorga_journal_file (empty: <directory>/journal.org)
#   under a year/month/day tree (--datetree year,month,day).
#   The CAPTURED stamp is made inactive: celorga writes an active one, and
#   Emacs and the Grove phone app show an active stamp in the body as an
#   agenda event, so every capture landed on that day's agenda (Emacs' %U
#   is inactive). docs/celorga-issues.md: C10.
# Archive (<space> m A): moves the subtree to its archive file. Asks first:
#   undoing touches two files, Kakoune's undo is not enough.
# Refile (<space> m r r): moves the subtree under another heading. Targets
#   look like Doom's "file/Parent/Child" (celorga-refile-targets.sh); pick
#   one with Tab, or the single target containing the typed text is used.
# Archive and refile work in org files and in the agenda (item under the cursor).
#===================================================

# --- capture --------------------------------------------------------------
declare-option -hidden str celorga_capture_template
declare-option -hidden str celorga_capture_target

define-command celorga-capture -docstring "celorga: capture (t task, n note, j journal)" %{
    enter-user-mode celorga-capture
}

define-command -hidden -params 1 celorga-capture-open %{
    set-option global celorga_capture_template %arg{1}
    edit -scratch *celorga-capture*
    execute-keys '%"_d'
    map buffer insert <a-ret> '<esc>: celorga-capture-commit<ret>'
    map buffer normal <a-ret> ': celorga-capture-commit<ret>'
    # Like Emacs, line 1 is ready as a heading. Pasted, not typed: typed in
    # insert mode, plugins such as auto-pairs could double the "*".
    evaluate-commands -save-regs '"' %{
        set-register dquote %sh{ [ "$1" = task ] && printf '* TODO ' || printf '* ' }
        execute-keys P
    }
    celorga-scratch-colors
    # ";l": cursor to the end of the prefix. (Entered with "a", the typed
    # text would join the selection and the line would show in its color.)
    execute-keys -with-hooks ';li'
    echo -markup "{Information}%opt{celorga_t_capture_hint}"
}

define-command -hidden celorga-capture-commit %{
    evaluate-commands -draft %{
        execute-keys '%'
        echo -to-file %sh{ printf '%s' "${TMPDIR:-/tmp}/celorga-capture-$kak_session" } -- %val{selection}
    }
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        tmp=${TMPDIR:-/tmp}/celorga-capture-$kak_session
        template=$kak_opt_celorga_capture_template
        if [ "$template" = journal ]; then
            target=${kak_opt_celorga_journal_file:-$kak_opt_celorga_directory/journal.org}
            set -- --datetree year,month,day; template=note
        else
            target=${kak_opt_celorga_capture_file:-$kak_opt_celorga_directory/inbox.org}
            set --
        fi
        # The prefix goes; "celorga capture --template task" adds the keyword.
        title=$(sed -n 1p "$tmp" | sed 's/^[[:space:]]*\**[[:space:]]*//; s/^TODO[[:space:]]\{1,\}//; s/[[:space:]]*$//')
        body=$(tail -n +2 "$tmp" | sed '/[^[:space:]]/,$!d')
        rm -f "$tmp"
        [ -n "$title" ] || { printf 'fail %s\n' "$(kq "$kak_opt_celorga_t_capture_no_title")"; exit; }
        mkdir -p "$(dirname "$target")"
        ep=$(date +%s)
        set -- "$@" --file "$target" --title "$title" --template "$template" --now "$(date -d "@$ep" +%Y-%m-%dT%H:%M)"
        [ -z "$body" ] || set -- "$@" --body "$body"
        if ! err=$(celorga capture "$@" --apply 2>&1 >/dev/null); then
            printf 'echo -debug %s\n' "$(kq "celorga capture: $err")"
            printf 'fail %s\n' "$(kq "$kak_opt_celorga_t_capture_failed")"
            exit
        fi
        # this entry's CAPTURED stamp becomes inactive (why: see above)
        stamp=$(LC_ALL=C date -d "@$ep" '+%Y-%m-%d %a %H:%M')
        sed -i "s/^\([[:blank:]]*CAPTURED:[[:blank:]]*\)<$stamp>[[:blank:]]*$/\1[$stamp]/" "$target"
        printf 'set-option global celorga_capture_target %s\n' "$(kq "$target")"
    }
    delete-buffer! *celorga-capture*
    celorga-reload %opt{celorga_capture_target}
    celorga-agenda-refresh
    echo -markup "{Information}%opt{celorga_t_capture_saved} %opt{celorga_capture_target}"
}

# --- archive --------------------------------------------------------------
# The target comes from the file's "#+ARCHIVE: archive/%s_archive::" line
# (Emacs org-archive-location; celorga-archive-target.sh), else FILE_archive.
# A missing target directory is created: celorga fails instead
# (docs/celorga-issues.md: C8).
declare-option -hidden str celorga_archive_target
declare-option -hidden str celorga_archive_label

define-command celorga-archive -docstring "celorga: move the subtree to its archive file (#+ARCHIVE; asks first)" %{
    celorga-target
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        f=$kak_opt_celorga_target_file
        h=$kak_opt_celorga_target_heading
        [ "$h" -gt 0 ] || { printf 'fail %s\n' "$(kq "$kak_opt_celorga_t_no_heading")"; exit; }
        t=$("$kak_opt_celorga_dir/celorga-archive-target.sh" "$f" 2>&1) ||
            { printf 'fail %s\n' "$(kq "$kak_opt_celorga_t_archive_target_err $t")"; exit; }
        label=${t#"$(cd "$(dirname "$f")" && pwd)"/}
        printf 'set-option global celorga_archive_target %s\n' "$(kq "$t")"
        printf 'set-option global celorga_archive_label %s\n' "$(kq "$label")"
        printf "info -title 'celorga archive' %%{%s\n-> %s\n\n%s}\n" \
            "$(sed -n "${h}p" "$f" | tr -d '{}')" "$(printf '%s' "$label" | tr -d '{}')" \
            "$(printf '%s' "$kak_opt_celorga_t_archive_confirm" | tr -d '{}')"
    }
    on-key %{
        info
        evaluate-commands %sh{
            [ "$kak_key" = y ] && echo celorga-archive-run ||
                printf "echo '%s'\n" "$(printf '%s' "$kak_opt_celorga_t_archive_cancelled" | sed "s/'/''/g")"
        }
    }
}

define-command -hidden celorga-archive-run %{
    nop %sh{ mkdir -p "$(dirname "$kak_opt_celorga_archive_target")" }
    celorga-cli archive --archive-file %opt{celorga_archive_target}
    celorga-reload %opt{celorga_archive_target}
    echo -markup "{Information}%opt{celorga_t_archived} %opt{celorga_archive_label}"
}

# --- refile ---------------------------------------------------------------
declare-option -hidden str celorga_refile_map
declare-option -hidden str celorga_refile_dst_file
declare-option -hidden int celorga_refile_dst_line
declare-option -hidden str celorga_refile_dst_label

define-command celorga-refile -docstring "celorga: move the subtree under another heading" %{
    celorga-target
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        h=$kak_opt_celorga_target_heading
        [ "$h" -gt 0 ] || { printf 'fail %s\n' "$(kq "$kak_opt_celorga_t_no_heading")"; exit; }
        map=${TMPDIR:-/tmp}/celorga-refile-$kak_session.tsv
        err=$(CELORGA_LANG=$kak_opt_celorga_lang "$kak_opt_celorga_dir/celorga-refile-targets.sh" \
                  "$kak_opt_celorga_directory" "$kak_opt_celorga_target_file" "$map" 2>&1) ||
            { printf 'fail %s\n' "$(kq "celorga refile: $err")"; exit; }
        printf 'set-option global celorga_refile_map %s\n' "$(kq "$map")"
        printf 'info -title Refile %s\n' "$(kq "$(sed -n "${h}p" "$kak_opt_celorga_target_file")

$kak_opt_celorga_t_refile_hint")"
    }
    prompt -shell-script-candidates %{ cut -f1 "$kak_opt_celorga_refile_map" } -on-abort %{ info } 'Refile -> ' %{
        info
        celorga-refile-pick %val{text}
    }
}

define-command -hidden -params 1 celorga-refile-pick %{
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        map=$kak_opt_celorga_refile_map
        row=$(awk -F '\t' -v t="$1" '$1 == t' "$map" | head -n 1)
        if [ -z "$row" ]; then
            rows=$(awk -F '\t' -v t="$1" 't != "" && index(tolower($1), tolower(t))' "$map")
            n=$(printf '%s' "$rows" | grep -c . || :)
            case $n in
                1) row=$rows ;;
                0) printf 'fail %s\n' "$(kq "celorga refile: $(printf "$kak_opt_celorga_t_refile_no_match" "$1")")"; exit ;;
                *) printf 'fail %s\n' "$(kq "celorga refile: $(printf "$kak_opt_celorga_t_refile_many" "$n")")"; exit ;;
            esac
        fi
        printf 'set-option global celorga_refile_dst_label %s\n' "$(kq "$(printf '%s' "$row" | cut -f1)")"
        printf 'set-option global celorga_refile_dst_file %s\n' "$(kq "$(printf '%s' "$row" | cut -f2)")"
        printf 'set-option global celorga_refile_dst_line %s\n' "$(printf '%s' "$row" | cut -f3)"
    }
    celorga-ensure-saved %opt{celorga_refile_dst_file}
    evaluate-commands %sh{
        # LINE 0 = the file itself: without --to-pos the subtree goes to the end.
        if [ "$kak_opt_celorga_refile_dst_line" -gt 0 ]; then
            echo 'celorga-cli refile --to-file %opt{celorga_refile_dst_file} --to-pos %opt{celorga_refile_dst_line}'
        else
            echo 'celorga-cli refile --to-file %opt{celorga_refile_dst_file}'
        fi
    }
    celorga-reload %opt{celorga_refile_dst_file}
    echo -markup "{Information}%opt{celorga_t_refiled} %opt{celorga_refile_dst_label}"
}
