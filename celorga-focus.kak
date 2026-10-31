#===================================================
# celorga -- focus screen (Focus HUD; inspired by Emacs org-focus-hud)
#
# Shows one task: state, path, plan, effort and clocked time, checklist,
# subtasks, LOGBOOK. To open it:
#   <space> m F   in an org file, the task the cursor is in
#   F             in the agenda, the item under the cursor
# On the screen (as in the org file: an action applies to what is under the
# cursor -- a checklist item, a subtask, or anywhere else the task itself):
#   <ret>          cycle a checkbox; on a subtask or the heading finish / reopen the task
#   <tab> <s-tab>  next / previous checklist item
#   F  open the subtask's screen  u  parent task
#   t  advance TODO               d  DONE (the note screen opens)
#   e  set effort                 n  add a note (LOGBOOK)
#   o  open the line in the file  r  refresh         q  close
#   <space> m ...  the org file's local keys
# No time tracking (clock in/out); the effort bar shows the total of the
# CLOCK entries in the file against the effort. The text is made in
# celorga-focus.sh (tests/focus-test.sh).
#===================================================

declare-option -hidden str celorga_focus_file
declare-option -hidden int celorga_focus_line            # the task heading line
declare-option -hidden str celorga_focus_title           # found by this if the line moves
declare-option -hidden int celorga_focus_parent
declare-option -hidden int celorga_focus_cursor
declare-option -hidden str-list celorga_focus_targets    # screen line -> "" | cb:N | li:N | task:N | log:N

set-face global OrgHudFrame    comment
set-face global OrgHudHeader   +b
set-face global OrgHudTitle    title
set-face global OrgHudLabel    attribute
set-face global OrgHudCheckbox keyword
set-face global OrgHudBar      value
set-face global OrgHudBarEmpty comment
set-face global OrgHudFooter   comment

# Checklist progress bar (focus screen, agenda, cookies in the org file):
# the color comes from the "N/M" and percentage next to it. Terminal colors,
# the same meaning in every theme.
# +f (final): in the org file the giallo color must not override the bar (measured).
set-face global OrgProgressLow   red+f            # 0-24%
set-face global OrgProgressMid   yellow+f         # 25-74%
set-face global OrgProgressHigh  green+f          # 75-99%
set-face global OrgProgressDone  blue+f           # 100% (only when everything is checked)
set-face global OrgProgressEmpty bright-black+f   # the empty part of the bar in the org file

# Both screens use it with "ref celorga-progress", after the general bar
# color. The effort bar ("55m / 2h  46%") does not match: no N/M next to it.
# The percentage is "50%" or "%50" (lang/*.tsv: pct); both forms match, so
# nothing needs redefining when the language changes.
add-highlighter shared/celorga-progress group
add-highlighter shared/celorga-progress/low  regex '(?=[█░])(█*)░*\]?\h\d+/\d+\h+(%(?:\d|1\d|2[0-4])\b|(?:\d|1\d|2[0-4])%)' 1:OrgProgressLow 2:OrgProgressLow
add-highlighter shared/celorga-progress/mid  regex '(?=[█░])(█*)░*\]?\h\d+/\d+\h+(%(?:2[5-9]|[3-6]\d|7[0-4])\b|(?:2[5-9]|[3-6]\d|7[0-4])%)' 1:OrgProgressMid 2:OrgProgressMid
add-highlighter shared/celorga-progress/high regex '(?=[█░])(█*)░*\]?\h\d+/\d+\h+(%(?:7[5-9]|[89]\d)\b|(?:7[5-9]|[89]\d)%)' 1:OrgProgressHigh 2:OrgProgressHigh
add-highlighter shared/celorga-progress/done regex '(?=[█░])(█*)░*\]?\h\d+/\d+\h+(%100\b|100%)' 1:OrgProgressDone 2:OrgProgressDone

define-command celorga-focus -docstring "celorga: focus screen of the task the cursor is in" %{
    celorga-target
    evaluate-commands %sh{
        [ "$kak_opt_celorga_target_heading" -gt 0 ] ||
            printf "fail '%s'\n" "$(printf '%s' "$kak_opt_celorga_t_no_heading" | sed "s/'/''/g")"
    }
    celorga-focus-show %opt{celorga_target_file} %opt{celorga_target_heading}
}

# celorga-focus-show FILE HEADING_LINE
define-command -hidden -params 2 celorga-focus-show %{
    set-option global celorga_focus_file %arg{1}
    set-option global celorga_focus_line %arg{2}
    set-option global celorga_focus_title ''
    celorga-focus-render 0
}

# Parameter: the line the cursor goes to; 0 = the first unchecked checklist item.
define-command -hidden -params 1 celorga-focus-render %{
    celorga-measure
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        text=${TMPDIR:-/tmp}/celorga-focus-$kak_session
        if ! cmds=$(CELORGA_LANG=$kak_opt_celorga_lang "$kak_opt_celorga_dir/celorga-focus.sh" \
                        "$kak_opt_celorga_focus_file" "$kak_opt_celorga_focus_line" \
                        "$kak_opt_celorga_width" "$text" "$kak_opt_celorga_focus_title" 2>&1); then
            printf 'fail %s\n' "$(kq "$(printf "$kak_opt_celorga_t_focus_failed" "$cmds")")"
            exit
        fi
        echo 'edit -scratch *celorga-focus*'
        echo 'set-option buffer readonly false'
        printf 'execute-keys -draft %s\n' "$(kq "%|cat $(kq "$text"); rm -f $(kq "$text")<ret>")"
        printf '%s\n' "$cmds"
        echo 'set-option buffer readonly true'
    }
    evaluate-commands %sh{
        line=$1
        [ "$line" -gt 0 ] || line=$kak_opt_celorga_focus_cursor
        eval "set -- $kak_quoted_opt_celorga_focus_targets"
        [ "$line" -le "$#" ] || line=$#
        echo "select $line.1,$line.1"
    }
}

hook global BufCreate \*celorga-focus\* %{
    set-option buffer celorga_context focus
    map buffer normal <ret>   ': celorga-focus-ret<ret>'
    map buffer normal F       ': celorga-focus<ret>'
    map buffer normal e       ': celorga-effort<ret>'
    map buffer normal <tab>   ': celorga-focus-next /<ret>'
    map buffer normal <s-tab> ': celorga-focus-next <lt>a-/<gt><ret>'
    map buffer normal t       ': celorga-todo toggle<ret>'
    map buffer normal d       ': celorga-todo set --status done<ret>'
    map buffer normal n       ': celorga-note-add<ret>'
    map buffer normal o       ': celorga-focus-goto<ret>'
    map buffer normal u       ': celorga-focus-up<ret>'
    map buffer normal r       ': celorga-focus-render %val{cursor_line}<ret>'
    map buffer normal q       ': delete-buffer<ret>'
    map buffer user   m       ': enter-user-mode celorga<ret>' -docstring 'celorga'

    # Order matters: later rules draw over earlier ones. The patterns for the
    # labels follow the language (re_focus_* in lang/*.tsv).
    add-highlighter buffer/celorga-focus group
    add-highlighter buffer/celorga-focus/header   line 2 OrgHudHeader
    add-highlighter buffer/celorga-focus/label    regex %opt{celorga_t_re_focus_label} 1:OrgHudLabel
    add-highlighter buffer/celorga-focus/todo     regex '\b(TODO|IN_PROGRESS|NEXT|WAITING|BLOCKED|HOLD)\b' 0:OrgAgendaTodo
    add-highlighter buffer/celorga-focus/done     regex '\b(DONE|CANCELED|CANCELLED)\b' 0:OrgAgendaDone
    add-highlighter buffer/celorga-focus/cb       regex '\[[ Xx-]\]' 0:OrgHudCheckbox
    add-highlighter buffer/celorga-focus/cbdone   regex '\[[Xx]\]\h([^│\n]*?)\h*│' 1:OrgCheckboxDone
    add-highlighter buffer/celorga-focus/bar      regex '█+' 0:OrgHudBar
    add-highlighter buffer/celorga-focus/barempty regex '░+' 0:OrgHudBarEmpty
    add-highlighter buffer/celorga-focus/progress ref celorga-progress
    add-highlighter buffer/celorga-focus/time     regex '\b\d{1,2}:\d{2}\b' 0:OrgAgendaTime
    add-highlighter buffer/celorga-focus/tags     regex '\h(:[^\h:\n]+)+:(?!\S)' 0:OrgAgendaTag
    add-highlighter buffer/celorga-focus/late     regex %opt{celorga_t_re_focus_late} 0:OrgAgendaOverdue
    add-highlighter buffer/celorga-focus/soon     regex %opt{celorga_t_re_focus_soon} 0:OrgAgendaDeadline
    add-highlighter buffer/celorga-focus/footer   regex '^\h\h\S+\h\S[^\n]*·[^\n]*' 0:OrgHudFooter
    add-highlighter buffer/celorga-focus/frame    regex '[╭╮╰╯│┌┐└┘─]+' 0:OrgHudFrame
    add-highlighter buffer/celorga-focus/boxtitle regex '┌─\h([^─\n]+?)\h─' 1:OrgHudTitle
}

# --- screen line -> target ----------------------------------------------------
# Org commands (celorga-target) act on the line under the cursor: on a
# checklist item that item (inside the task), on a subtask the subtask,
# anywhere else the task itself.
define-command -hidden celorga-target-focus %{
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        eval "set -- $kak_quoted_opt_celorga_focus_targets"
        t=
        [ "$kak_cursor_line" -le "$#" ] && shift $((kak_cursor_line - 1)) && t=$1
        line=$kak_opt_celorga_focus_line heading=$kak_opt_celorga_focus_line
        case $t in
            cb:*) line=${t#cb:} ;;
            task:*) line=${t#task:} heading=$line ;;
        esac
        echo "set-option global celorga_target_file $(kq "$kak_opt_celorga_focus_file")"
        echo "set-option global celorga_target_line $line"
        echo "set-option global celorga_target_heading $heading"
        echo "set-option global celorga_target_from focus"
    }
    celorga-ensure-saved %opt{celorga_target_file}
}
define-command -hidden celorga-return-focus %{ celorga-focus-render %val{cursor_line} }

# Like <ret> in the org file: on a checklist item cycle the checkbox, on a
# subtask or the heading line finish / reopen the task (DONE opens the note screen).
define-command -hidden celorga-focus-ret %{
    evaluate-commands %sh{
        eval "set -- $kak_quoted_opt_celorga_focus_targets"
        [ "$kak_cursor_line" -le "$#" ] && shift $((kak_cursor_line - 1)) || exit 0
        case $1 in
            cb:*) printf '%s\n' 'celorga-target' 'celorga-cli checkbox cycle --fix-cookies' ;;
            task:*) echo 'celorga-todo-dwim' ;;
            *) printf "echo -markup '{Information}%s'\n" "$(printf '%s' "$kak_opt_celorga_t_focus_ret_hint" | sed "s/'/''/g")" ;;
        esac
    }
}

# Next / previous checklist item: the search key is the parameter (/ or <a-/>).
define-command -hidden -params 1 celorga-focus-next %{
    try %{ execute-keys "%arg{1}^│\h+\[[ Xx-]\]<ret>;" } catch %{ echo %opt{celorga_t_focus_no_item} }
}

define-command -hidden celorga-focus-goto %{
    evaluate-commands %sh{
        eval "set -- $kak_quoted_opt_celorga_focus_targets"
        line=$kak_opt_celorga_focus_line
        [ "$kak_cursor_line" -le "$#" ] && shift $((kak_cursor_line - 1)) && case $1 in *:*) line=${1#*:} ;; esac
        echo "edit -existing %opt{celorga_focus_file} $line"
        echo 'execute-keys vc'
    }
}

define-command -hidden celorga-focus-up %{
    evaluate-commands %sh{
        [ "$kak_opt_celorga_focus_parent" -gt 0 ] ||
            { printf "fail '%s'\n" "$(printf '%s' "$kak_opt_celorga_t_focus_no_parent" | sed "s/'/''/g")"; exit; }
        echo "celorga-focus-show %opt{celorga_focus_file} $kak_opt_celorga_focus_parent"
    }
}
