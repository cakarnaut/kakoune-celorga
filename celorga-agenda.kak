#===================================================
# celorga -- agenda (Emacs org-agenda / org-todo-list)
#
#   :celorga-agenda [DATE]  weekly agenda            (<space> a)
#   :celorga-todo-list      all open TODOs           (<space> m T)
# Both in the *celorga-agenda* buffer (as in Emacs). There:
#   <ret>  go to the item's file         t      advance the TODO state
#   $      archive (asks first)          /      tag filter (empty = clear)
#   F      the item's focus screen       e      set effort (as in the Emacs agenda)
#   f / b  next / previous week          .      today (weekly view)
#   r      refresh                       q      close
#   <space> m ...  the org file's local keys, on the item under the cursor
# When the cursor reaches an item, its file:line shows in the status line.
# celorga computes the data; the layout is in celorga-agenda.sh (tests/agenda-test.sh).
#===================================================

declare-option -docstring "how many days the agenda shows" int celorga_agenda_span 7

declare-option -hidden str celorga_agenda_view week          # week | todo
declare-option -hidden str celorga_agenda_from
declare-option -hidden str celorga_agenda_tag                # the "/" filter, empty = none
declare-option -hidden str-list celorga_agenda_alltags
declare-option -hidden str-list celorga_agenda_targets       # screen line -> "FILE:LINE" | ""
declare-option -hidden int celorga_agenda_today_line
declare-option -hidden int celorga_agenda_info_line

set-face global OrgAgendaDay      header
set-face global OrgAgendaToday    title
set-face global OrgAgendaCategory comment
set-face global OrgAgendaTodo     keyword
set-face global OrgAgendaDone     comment
# Overdue / upcoming deadline: the terminal's red and yellow (same meaning in every theme)
set-face global OrgAgendaOverdue  red
set-face global OrgAgendaDeadline yellow
set-face global OrgAgendaTime     value
set-face global OrgAgendaTag      attribute

# --- opening / views ---------------------------------------------------
define-command celorga-agenda -params 0..1 -docstring "celorga-agenda [DATE]: weekly agenda (clears the filter)" %{
    set-option global celorga_agenda_tag ''
    celorga-agenda-week %arg{@}
}

define-command celorga-todo-list -docstring "celorga: all open TODOs (Emacs org-todo-list)" %{
    set-option global celorga_agenda_tag ''
    set-option global celorga_agenda_view todo
    celorga-agenda-render 0
}

# Weekly view keeping the filter (., f, b).
define-command -hidden -params 0..1 celorga-agenda-week %{
    evaluate-commands %sh{
        from=$(date -d "${1:-today}" +%F 2>/dev/null) ||
            { printf "fail '%s'\n" "$(printf '%s' "$kak_opt_celorga_t_agenda_bad_date" | sed "s/'/''/g")"; exit; }
        echo "set-option global celorga_agenda_from $from"
    }
    set-option global celorga_agenda_view week
    celorga-agenda-render 0
}

define-command -hidden -params 1 celorga-agenda-shift %{
    evaluate-commands %sh{
        [ "$kak_opt_celorga_agenda_view" = week ] ||
            { printf "fail '%s'\n" "$(printf '%s' "$kak_opt_celorga_t_agenda_no_week" | sed "s/'/''/g")"; exit; }
        n=$(printf '%+d' $(( $1 * kak_opt_celorga_agenda_span )))
        echo "celorga-agenda-week $(date -d "$kak_opt_celorga_agenda_from $n day" +%F)"
    }
}

# Parameter: the line the cursor goes to; 0 = today (or the first item).
define-command -hidden -params 1 celorga-agenda-render %{
    celorga-measure
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        text=${TMPDIR:-/tmp}/celorga-agenda-$kak_session
        [ "$kak_opt_celorga_agenda_view" = week ] &&
            set -- "$kak_opt_celorga_agenda_from" "$kak_opt_celorga_agenda_span" || set --
        if ! cmds=$(CELORGA_LANG=$kak_opt_celorga_lang "$kak_opt_celorga_dir/celorga-agenda.sh" \
                        "$kak_opt_celorga_agenda_view" "$kak_opt_celorga_directory" \
                        "$text" "$kak_opt_celorga_width" "$kak_opt_celorga_agenda_tag" "$@" 2>&1); then
            printf 'fail %s\n' "$(kq "celorga agenda: $cmds")"
            exit
        fi
        echo 'edit -scratch *celorga-agenda*'
        echo 'set-option buffer readonly false'
        # The commands run after this block: the file is removed inside the pipe.
        printf 'execute-keys -draft %s\n' "$(kq "%|cat $(kq "$text"); rm -f $(kq "$text")<ret>")"
        printf '%s\n' "$cmds"
        echo 'set-option buffer readonly true'
    }
    add-highlighter -override buffer/celorga-agenda-today line %opt{celorga_agenda_today_line} OrgAgendaToday
    evaluate-commands %sh{
        line=$1
        [ "$line" -gt 0 ] || line=$kak_opt_celorga_agenda_today_line
        eval "set -- $kak_quoted_opt_celorga_agenda_targets"
        [ "$line" -gt 0 ] || line=1
        [ "$line" -le "$#" ] || line=$#      # the list may have shrunk (DONE items drop out)
        echo "select $line.1,$line.1"
    }
}

define-command -hidden celorga-agenda-refresh %{
    evaluate-commands "celorga-agenda-refresh-%opt{celorga_context}"
}
define-command -hidden celorga-agenda-refresh-agenda %{ celorga-agenda-render %val{cursor_line} }
define-command -hidden celorga-agenda-refresh-org nop

# --- buffer: keys and colors (once, when the buffer is created) ----------
hook global BufCreate \*celorga-agenda\* %{
    set-option buffer celorga_context agenda
    map buffer normal <ret> ': celorga-agenda-goto<ret>'
    map buffer normal t     ': celorga-todo toggle<ret>'
    map buffer normal $     ': celorga-archive<ret>'
    map buffer normal F     ': celorga-focus<ret>'
    map buffer normal e     ': celorga-effort<ret>'
    map buffer normal /     ': celorga-agenda-filter<ret>'
    map buffer normal f     ': celorga-agenda-shift 1<ret>'
    map buffer normal b     ': celorga-agenda-shift -1<ret>'
    map buffer normal .     ': celorga-agenda-week<ret>'
    map buffer normal r     ': celorga-agenda-refresh<ret>'
    map buffer normal q     ': delete-buffer<ret>'
    map buffer user   m     ': enter-user-mode celorga<ret>' -docstring 'celorga'

    # Same look as the focus screen (OrgHud* faces and the progress colors
    # celorga-progress are in celorga-focus.kak).
    # Patterns are quoted: an unquoted space splits the argument and the rest
    # of the hook silently does not run. [^\n]: in Kakoune "." matches the
    # newline too. No alternation (a|b) inside lookarounds. The patterns for
    # the labels follow the language (re_agenda_* in lang/*.tsv).
    add-highlighter buffer/celorga-agenda group
    add-highlighter buffer/celorga-agenda/header   line 2 OrgHudHeader
    add-highlighter buffer/celorga-agenda/day      regex '^\h▌[^\n]*' 0:OrgAgendaDay
    add-highlighter buffer/celorga-agenda/stripe   regex '^\h(▌)' 1:OrgHudBar
    add-highlighter buffer/celorga-agenda/time     regex '\b\d{1,2}:\d{2}\b' 0:OrgAgendaTime
    add-highlighter buffer/celorga-agenda/todo     regex '\b(TODO|IN_PROGRESS|NEXT|WAITING|BLOCKED|HOLD)\b' 0:OrgAgendaTodo
    add-highlighter buffer/celorga-agenda/deadline regex %opt{celorga_t_re_agenda_soon} 0:OrgAgendaDeadline
    add-highlighter buffer/celorga-agenda/overdue  regex %opt{celorga_t_re_agenda_late} 0:OrgAgendaOverdue
    add-highlighter buffer/celorga-agenda/tag      regex '\h(:[^\h:\n]+)+:(?!\S)' 0:OrgAgendaTag
    add-highlighter buffer/celorga-agenda/category regex '\h\h([^\h:│]+)$' 1:OrgAgendaCategory
    add-highlighter buffer/celorga-agenda/bar      regex '█+' 0:OrgHudBar
    add-highlighter buffer/celorga-agenda/barempty regex '░+' 0:OrgHudBarEmpty
    add-highlighter buffer/celorga-agenda/progress ref celorga-progress
    add-highlighter buffer/celorga-agenda/done     regex '^\h{3}[^\n]*?\b(?:DONE|CANCELED|CANCELLED)\b[^\n]*' 0:OrgAgendaDone
    add-highlighter buffer/celorga-agenda/frame    regex '[╭╮╰╯│]+|─+' 0:OrgHudFrame

    hook buffer NormalIdle .* celorga-agenda-info
}

# --- line -> item -----------------------------------------------------------
# The item under the cursor -> celorga_target_* (fail if none). The info line
# also counts as "shown" for this line: otherwise the file:line message from
# NormalIdle immediately replaced the result of the operation (a warning,
# "Moved ->" ...).
define-command -hidden celorga-agenda-item %{
    evaluate-commands %sh{
        eval "set -- $kak_quoted_opt_celorga_agenda_targets"
        [ "$kak_cursor_line" -le "$#" ] && shift $((kak_cursor_line - 1)) && [ -n "$1" ] ||
            { printf "fail '%s'\n" "$(printf '%s' "$kak_opt_celorga_t_agenda_no_item" | sed "s/'/''/g")"; exit; }
        printf "set-option global celorga_target_file '%s'\n" "$(printf '%s' "${1%:*}" | sed "s/'/''/g")"
        echo "set-option global celorga_target_line ${1##*:}"
        echo "set-option global celorga_target_heading ${1##*:}"
        echo "set-option global celorga_target_from agenda"
        echo "set-option buffer celorga_agenda_info_line $kak_cursor_line"
    }
}

define-command -hidden celorga-target-agenda %{
    celorga-agenda-item
    celorga-ensure-saved %opt{celorga_target_file}
}
define-command -hidden celorga-return-agenda %{ celorga-agenda-refresh }

define-command -hidden celorga-agenda-goto %{
    celorga-agenda-item
    edit -existing %opt{celorga_target_file} %opt{celorga_target_line}
    execute-keys vc
}

define-command -hidden celorga-agenda-info %{
    evaluate-commands %sh{
        [ "$kak_cursor_line" = "$kak_opt_celorga_agenda_info_line" ] && exit
        echo "set-option buffer celorga_agenda_info_line $kak_cursor_line"
        eval "set -- $kak_quoted_opt_celorga_agenda_targets"
        [ "$kak_cursor_line" -le "$#" ] || exit 0
        shift $((kak_cursor_line - 1))
        [ -n "$1" ] || exit 0
        printf "echo -markup '{Information}%s'\n" "$(printf '%s' "$1" | sed "s|^$HOME/|~/|; s/'/''/g")"
    }
}

# Tags are inherited (celorga-tags.sh): a heading under :gym: shows for "gym" too.
define-command -hidden celorga-agenda-filter %{
    prompt -init %opt{celorga_agenda_tag} -shell-script-candidates %{
        eval "set -- $kak_quoted_opt_celorga_agenda_alltags"
        printf '%s\n' "$@"
    } "%opt{celorga_t_agenda_tag_prompt}: " %{
        set-option global celorga_agenda_tag %sh{ printf '%s' "$kak_text" | tr -d ': ' }
        celorga-agenda-render 0
    }
}
