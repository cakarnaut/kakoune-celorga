#===================================================
# celorga -- core and in-file operations
#
# Editing is the celorga CLI's job wherever it can do it: the buffer is
# written, "celorga ... --apply" changes the file, the buffer is reloaded.
# What celorga cannot do yet (LOGBOOK notes, moving headings, a few
# workarounds listed in README.md) lives in the scripts next to this file,
# each with tests under tests/.
# Highlighting comes from giallo-kak with celorga's TextMate grammar; the
# plugin works without giallo too.
#===================================================

# The plugin's directory: scripts are called from here, wherever it is installed.
declare-option -hidden str celorga_dir %sh{ dirname "$kak_source" }

declare-option -docstring "root of the org files (Emacs org-directory). Agenda, TODO list and refile scan it with its subdirectories." \
    str celorga_directory %sh{ printf '%s' "$HOME/org" }
declare-option -docstring "file capture writes to; empty means <celorga_directory>/inbox.org" \
    str celorga_capture_file
declare-option -docstring "file of the journal capture (<space> c j, year/month/day date tree); empty means <celorga_directory>/journal.org (as in Doom)" \
    str celorga_journal_file

# Allow "~/org": Kakoune does not expand ~ in option values.
hook global GlobalSetOption 'celorga_(directory|capture_file|journal_file)=~.*' %{
    evaluate-commands %sh{
        name=${kak_hook_param%%=*}
        value=$HOME${kak_hook_param#*=\~}
        printf "set-option global %s '%s'\n" "$name" "$(printf '%s' "$value" | sed "s/'/''/g")"
    }
}

# filetype org2: Celorga's compatibility name (also its Vim plugin's and its
# grammar's scope), which giallo and kak-lsp map to the grammar and server.
hook global BufCreate .*\.(org|org2|org_archive|org2_archive)$ %{
    set-option buffer filetype org2
}

# --- giallo ----------------------------------------------------------
# When a file changes on disk and is reloaded with edit!, giallo leaves the
# changed lines uncolored from the second reload on; giallo-rehighlight does
# not fix it (measured: re-init 9/9, rehighlight 3/9; reproducible without
# this plugin). Registering the buffer again does. No-op without giallo.
define-command -hidden celorga-refresh-highlight %{
    try %{
        set-option buffer giallo_last_update_ms 0
        set-option buffer giallo_buf_update_timestamp -1
        giallo-init-buffer
    }
}

# Width of the agenda and focus screens: room for a line-number column, at
# most 100 because wider boxes are hard to read.
declare-option -hidden int celorga_width 80
define-command -hidden celorga-measure %{
    set-option global celorga_width %sh{
        w=$((kak_window_width - 8))
        [ "$w" -le 100 ] || w=100
        [ "$w" -ge 40 ] || w=40
        echo "$w"
    }
}

# Org screens not backed by a file (capture, outline): no filetype org2 --
# the org keys and the language server make no sense there and would fail.
# Colored by giallo only; registered again when the content changed.
define-command -hidden celorga-scratch-colors %{
    try %{
        set-option buffer giallo_lang org2
        evaluate-commands %sh{
            [ "$kak_opt_giallo_enabled" = true ] && echo celorga-refresh-highlight || echo giallo-enable
        }
    }
}

# --- target ---------------------------------------------------------------
# Where a celorga command applies. celorga_context depends on the buffer
# ("agenda" only in the agenda buffer), so one command works in both places.
#   org:    the buffer is written; line = cursor line, heading = the heading
#           at or above the cursor (0 if none)
#   agenda: the item under the cursor (celorga-agenda.kak)
#   focus:  the checklist item or task under the cursor (celorga-focus.kak)
declare-option -hidden str celorga_context org
declare-option -hidden str celorga_target_file
declare-option -hidden int celorga_target_line
declare-option -hidden int celorga_target_heading
declare-option -hidden str celorga_target_from

define-command -hidden celorga-target %{
    evaluate-commands "celorga-target-%opt{celorga_context}"
}

define-command -hidden celorga-target-org %{
    evaluate-commands -no-hooks write
    set-option global celorga_target_file %val{buffile}
    set-option global celorga_target_line %val{cursor_line}
    set-option global celorga_target_from org
    set-option global celorga_target_heading %sh{
        awk -v n="$kak_cursor_line" 'NR > n { exit } /^\*+[ \t]/ { h = NR } END { print h + 0 }' "$kak_buffile"
    }
}

# celorga-cli SUBCOMMAND [FLAG...]: runs celorga on the target, reloads the
# file, puts the cursor back (refreshes the agenda in the agenda).
# checkbox takes only --line; the others take the heading line as --pos.
define-command -hidden -params 1.. celorga-cli %{
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        command -v celorga >/dev/null || { printf 'fail %s\n' "$(kq "$kak_opt_celorga_t_no_cli")"; exit; }
        f=$kak_opt_celorga_target_file
        h=$kak_opt_celorga_target_heading
        if [ "$1" = checkbox ]; then
            set -- "$@" --line "$kak_opt_celorga_target_line"
        else
            [ "$h" -gt 0 ] || { printf 'fail %s\n' "$(kq "$kak_opt_celorga_t_no_heading")"; exit; }
            # WORKAROUND (docs/celorga-issues.md: C3, C5): "SCHEDULED:<" without a
            # space confuses celorga's writers; dates on the line of CLOSED are
            # lost when a task is reopened, and when a closed task moves to
            # another closed state (DONE -> CANCELED: celorga turns the whole
            # line into "CLOSED: <..>"). Before every todo operation CLOSED
            # moves to a line of its own; after closing it is merged back.
            case "$1" in
                todo) "$kak_opt_celorga_dir/celorga-fix-planning.sh" "$f" "$h" closed ;;
                plan) "$kak_opt_celorga_dir/celorga-fix-planning.sh" "$f" "$h" ;;
            esac
            set -- "$@" --pos "$h"
        fi
        # WORKAROUND (docs/celorga-issues.md: C1, C7): celorga does not advance
        # repeating tasks, and plan set drops the time, repeater and warning
        # delay of the stamp it changes.
        r=$kak_opt_celorga_dir/celorga-repeat.sh
        kw() { sed -n "${h}p" "$f" | sed -nE 's/^\*+[[:blank:]]+([A-Z_]+)([[:blank:]].*)?$/\1/p'; }
        case "$1" in
            todo) old=$(kw) ;;
            plan) [ "$2" = set ] && kind=${4:-} && extras=$("$r" extras "$f" "$h" "$kind") ;;
        esac
        if ! err=$(celorga "$@" --file "$f" --apply 2>&1 >/dev/null); then
            printf 'echo -debug %s\n' "$(kq "celorga $*: $err")"
            msg=$(printf '%s\n' "$err" | sed -n 's/^Error: //p' | head -n 1)
            printf 'fail %s\n' "$(kq "celorga: ${msg:-$kak_opt_celorga_t_cli_failed}")"
        elif [ "$1" = todo ]; then
            new=$(kw)
            case $new in DONE|CANCELED|CANCELLED)
                if m=$("$r" done "$f" "$h" "$old" "$new"); then
                    printf 'echo -markup %s\n' "$(kq "{Information}$kak_opt_celorga_t_repeat_done $(printf '%s' "$m" | tr '\n' ' ')")"
                else
                    # no repeater: CLOSED onto the single planning line, as Org and Grove write it
                    "$kak_opt_celorga_dir/celorga-fix-planning.sh" "$f" "$h" merge || :
                fi
            esac
        elif [ "$1" = plan ] && [ -n "${extras:-}" ]; then
            "$r" restore "$f" "$h" "$kind" "$extras" || :
        fi
    }
    celorga-reload %opt{celorga_target_file}
    evaluate-commands "celorga-return-%opt{celorga_target_from}"
}

# Reload the file from disk if it is open in a buffer; do not open it.
# -no-hooks: the hooks sent giallo several buffer versions at once, the
# replies got mixed up and lines stayed uncolored.
define-command -hidden -params 1 celorga-reload %{
    try %{
        evaluate-commands -buffer %arg{1} %{
            evaluate-commands -no-hooks edit!
            celorga-refresh-highlight
        }
    }
}

# edit! moves the cursor down when the cursor's line changed (measured);
# put it back on the line it was on before the operation.
define-command -hidden celorga-return-org %{
    select "%opt{celorga_target_line}.1,%opt{celorga_target_line}.1"
}

# Before writing to a file from the agenda: stop if the file is open with
# unsaved changes -- reloading it would throw them away.
declare-option -hidden bool celorga_modified
define-command -hidden -params 1 celorga-ensure-saved %{
    set-option global celorga_modified false
    try %{ evaluate-commands -buffer %arg{1} %{ set-option global celorga_modified %val{modified} } }
    evaluate-commands %sh{
        [ "$kak_opt_celorga_modified" = false ] ||
            printf "fail '%s'\n" "$(printf "$kak_opt_celorga_t_unsaved" "$(basename "$1")" | sed "s/'/''/g")"
    }
}

# --- <ret>: cycle a checkbox, or finish / reopen a task ---------------------
# Start of a list item, by celorga's contract: the checkbox must start the
# item; a "*" in column 0 is a heading, not an item. A bare \[[ xX-]\]
# matched org links ([[url][x]]).
declare-option -hidden str celorga_item_re '^(?:\h*[-+]|\h+\*|\h*\d+[.)])\h+'
declare-option -hidden str celorga_item

define-command celorga-toggle-item \
    -docstring "celorga: cycle the checkbox ([ ] -> [-] -> [X]), or finish / reopen the task" %{
    try %{
        execute-keys -draft x "s%opt{celorga_item_re}\[[ xX-]\]<ret>"
        set-option global celorga_item checkbox
    } catch %{ try %{
        # Headings with a keyword only: on a plain heading celorga invents IN_PROGRESS.
        execute-keys -draft x "s^\*+\h+(?:TODO|IN_PROGRESS|DONE|CANCELED|CANCELLED)(?:\h|$)<ret>"
        set-option global celorga_item todo
    } catch %{ try %{
        execute-keys -draft x "s^\*+\h<ret>"
        set-option global celorga_item event
    } catch %{
        set-option global celorga_item none
    } } }
    evaluate-commands "celorga-toggle-%opt{celorga_item}"
}

define-command -hidden celorga-toggle-checkbox %{
    celorga-target
    celorga-cli checkbox cycle --fix-cookies
}
define-command -hidden celorga-toggle-todo %{ celorga-todo-dwim }
define-command -hidden celorga-toggle-event %{ celorga-event-advance }
define-command -hidden celorga-toggle-none %{
    echo -markup "{Information}%opt{celorga_t_toggle_none}"
}

# Like Emacs org-toggle-checkbox: check / uncheck, no cycle.
define-command celorga-checkbox-toggle -docstring "celorga: check / uncheck the checkbox" %{
    try %{
        execute-keys -draft x "s%opt{celorga_item_re}\[[xX]\]<ret>"
        set-option global celorga_item unchecked
    } catch %{ try %{
        execute-keys -draft x "s%opt{celorga_item_re}\[[ -]\]<ret>"
        set-option global celorga_item checked
    } catch %{
        fail %opt{celorga_t_no_checkbox}
    } }
    celorga-target
    celorga-cli checkbox set --status %opt{celorga_item} --fix-cookies
}

# --- TODO state -------------------------------------------------------------
# celorga-todo toggle | celorga-todo set --status todo|in_progress|done|canceled
# Ending in DONE opens the note screen (Emacs org-log-done 'note).
define-command celorga-todo -params 1.. -docstring "celorga-todo toggle | set --status STATUS" %{
    celorga-target
    evaluate-commands %sh{
        # toggle must not invent IN_PROGRESS on a heading without a keyword; set is a deliberate choice.
        [ "$1" = toggle ] || exit 0
        sed -n "${kak_opt_celorga_target_heading}p" "$kak_opt_celorga_target_file" 2>/dev/null |
            grep -qE '^\*+[[:blank:]]+(TODO|IN_PROGRESS|DONE|CANCELED|CANCELLED)([[:blank:]]|$)' ||
            printf "fail '%s'\n" "$(printf '%s' "$kak_opt_celorga_t_no_todo_kw" | sed "s/'/''/g")"
    }
    celorga-cli todo %arg{@}
    evaluate-commands %sh{
        sed -n "${kak_opt_celorga_target_heading}p" "$kak_opt_celorga_target_file" |
            grep -qE '^\*+[[:blank:]]+DONE([[:blank:]]|$)' && echo "celorga-note-open 'CLOSING NOTE'"
    }
}

# <ret> (Doom +org/dwim-at-point): an open task becomes DONE in one press, a
# closed one (DONE, CANCELED) becomes TODO again. In-between states with
# <space> m t. A heading without a keyword: its repeating date moves on (an
# "event", as Grove calls it).
define-command -hidden celorga-todo-dwim %{
    celorga-target
    evaluate-commands %sh{
        kw=$(sed -n "${kak_opt_celorga_target_heading}p" "$kak_opt_celorga_target_file" 2>/dev/null |
             sed -nE 's/^\*+[[:blank:]]+(TODO|IN_PROGRESS|DONE|CANCELED|CANCELLED)([[:blank:]].*)?$/\1/p')
        case $kw in
            '') echo 'celorga-event-advance' ;;
            DONE|CANCELED|CANCELLED) echo 'celorga-todo set --status todo' ;;
            *) echo 'celorga-todo set --status done' ;;
        esac
    }
}

# A heading without a keyword (an "event" in the Grove phone app): its
# repeating SCHEDULED/DEADLINE or dedicated timestamp line moves on; the
# heading and LOGBOOK stay untouched (celorga-repeat.sh event). Without a
# repeater only a message.
define-command -hidden celorga-event-advance %{
    celorga-target
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        h=$kak_opt_celorga_target_heading
        [ "$h" -gt 0 ] || { printf 'fail %s\n' "$(kq "$kak_opt_celorga_t_no_heading")"; exit; }
        m=$(CELORGA_LANG=$kak_opt_celorga_lang "$kak_opt_celorga_dir/celorga-repeat.sh" event \
                "$kak_opt_celorga_target_file" "$h" 2>&1) && rc=0 || rc=$?
        case $rc in
            0)  echo 'celorga-reload %opt{celorga_target_file}'
                echo 'evaluate-commands "celorga-return-%opt{celorga_target_from}"'
                printf 'echo -markup %s\n' "$(kq "{Information}$kak_opt_celorga_t_event_done $(printf '%s' "$m" | tr '\n' ' ')")" ;;
            3)  printf 'echo -markup %s\n' "$(kq "{Information}$kak_opt_celorga_t_event_none")" ;;
            *)  printf 'fail %s\n' "$(kq "celorga: $m")" ;;
        esac
    }
}

# --- notes (LOGBOOK) ------------------------------------------------------------
# On DONE a "CLOSING NOTE" (Emacs org-log-done 'note), on request a "Note
# taken on" (Emacs org-add-note) goes into the heading's :LOGBOOK:. celorga
# has no command that writes a free-text note: celorga-insert-note.sh. The
# target is kept separately: another celorga operation may change
# celorga_target_* while the note is being written.
declare-option -hidden str celorga_note_title
declare-option -hidden str celorga_note_file
declare-option -hidden int celorga_note_heading
declare-option -hidden int celorga_note_line
declare-option -hidden str celorga_note_from

define-command celorga-note-add -docstring "celorga: add a note to the heading (LOGBOOK; Emacs org-add-note)" %{
    celorga-target
    evaluate-commands %sh{
        [ "$kak_opt_celorga_target_heading" -gt 0 ] ||
            printf "fail '%s'\n" "$(printf '%s' "$kak_opt_celorga_t_no_heading" | sed "s/'/''/g")"
    }
    celorga-note-open 'Note taken on'
}

define-command -hidden -params 1 celorga-note-open %{
    set-option global celorga_note_title %arg{1}
    set-option global celorga_note_file %opt{celorga_target_file}
    set-option global celorga_note_heading %opt{celorga_target_heading}
    set-option global celorga_note_line %opt{celorga_target_line}
    set-option global celorga_note_from %opt{celorga_target_from}
    edit -scratch *celorga-note*
    execute-keys '%"_d'
    map buffer insert <a-ret> '<esc>: celorga-note-commit<ret>'
    map buffer normal <a-ret> ': celorga-note-commit<ret>'
    # -with-hooks: execute-keys runs without hooks and so would the insert
    # mode it enters (plugins on InsertChar would not run).
    execute-keys -with-hooks i
    echo -markup "{Information}%arg{1}%opt{celorga_t_note_hint}"
}

define-command -hidden celorga-note-commit %{
    evaluate-commands -draft %{
        execute-keys '%'
        echo -to-file %sh{ printf '%s' "${TMPDIR:-/tmp}/celorga-note-$kak_session" } -- %val{selection}
    }
    evaluate-commands %sh{
        note=${TMPDIR:-/tmp}/celorga-note-$kak_session
        err=$(CELORGA_LANG=$kak_opt_celorga_lang "$kak_opt_celorga_dir/celorga-insert-note.sh" \
                  "$kak_opt_celorga_note_file" "$kak_opt_celorga_note_heading" "$note" "$kak_opt_celorga_note_title" 2>&1)
        rc=$?
        rm -f "$note"
        [ "$rc" = 0 ] || printf "fail '%s'\n" "$(printf '%s %s' "$kak_opt_celorga_t_note_failed" "$err" | sed "s/'/''/g")"
    }
    delete-buffer! *celorga-note*
    set-option global celorga_target_file %opt{celorga_note_file}
    set-option global celorga_target_line %opt{celorga_note_line}
    set-option global celorga_target_from %opt{celorga_note_from}
    celorga-reload %opt{celorga_target_file}
    evaluate-commands "celorga-return-%opt{celorga_target_from}"
}

# --- effort (Emacs org-set-effort; Doom SPC m c e, e in the agenda) -------------
# celorga writes it: "property-view edit" puts the drawer where Emacs expects
# it (after the planning line) and changes an existing value. Its
# --if-revision is the sha256 of the file's content.
define-command celorga-effort -docstring "celorga: set the effort (Emacs org-set-effort)" %{
    celorga-target
    evaluate-commands %sh{
        [ "$kak_opt_celorga_target_heading" -gt 0 ] ||
            printf "fail '%s'\n" "$(printf '%s' "$kak_opt_celorga_t_no_heading" | sed "s/'/''/g")"
    }
    # The current effort shows in the prompt (not pre-filled: the new value
    # would be appended to it and become invalid). An empty answer changes nothing.
    evaluate-commands %sh{
        cur=$(awk -v h="$kak_opt_celorga_target_heading" '
            NR <= h { next }
            !d && /^[ \t]*(SCHEDULED|DEADLINE|CLOSED):/ { next }
            !d && /^[ \t]*:PROPERTIES:[ \t]*$/ { d = 1; next }
            !d || /^[ \t]*:END:/ { exit }
            tolower($0) ~ /^[ \t]*:effort:/ { sub(/^[ \t]*:[^:]+:[ \t]*/, ""); print; exit }
        ' "$kak_opt_celorga_target_file")
        printf "prompt '%s' %%{ celorga-effort-set %%val{text} }\n" \
            "$(printf '%s%s -- 1:30, 90m, 1.5h: ' "$kak_opt_celorga_t_effort" "${cur:+ ($kak_opt_celorga_t_effort_now $cur)}" | sed "s/'/''/g")"
    }
}

define-command -hidden -params 1 celorga-effort-set %{
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        [ -n "$1" ] || { printf 'fail %s\n' "$(kq "$kak_opt_celorga_t_effort_unchanged")"; exit; }
        v=$(CELORGA_LANG=$kak_opt_celorga_lang "$kak_opt_celorga_dir/celorga-effort.sh" "$1" 2>&1) ||
            { printf 'fail %s\n' "$(kq "celorga: $v")"; exit; }
        f=$kak_opt_celorga_target_file
        sum=$(sha256sum "$f" 2>/dev/null || shasum -a 256 "$f")
        if ! err=$(celorga property-view edit --dir "$(dirname "$f")" --file "$(basename "$f")" --kind heading \
                       --line "$kak_opt_celorga_target_heading" --property Effort --value "$v" \
                       --if-revision "sha256:${sum%% *}" --apply 2>&1 >/dev/null); then
            printf 'echo -debug %s\n' "$(kq "celorga property-view edit: $err")"
            printf 'fail %s\n' "$(kq "celorga: $(printf '%s\n' "$err" | sed -n 's/^Error: //p' | head -n 1)")"
        fi
    }
    celorga-reload %opt{celorga_target_file}
    evaluate-commands "celorga-return-%opt{celorga_target_from}"
    echo -markup "{Information}%opt{celorga_t_effort_set}"
}

# --- heading structure ----------------------------------------------------------
# celorga has no command for it; the text work is in celorga-structure.sh. It
# does not write the file: the buffer goes through the script and back, one
# "u" undoes it. If the script fails the buffer is left alone.
#   promote | demote | up | down | insert (new item/heading, enters insert)
define-command -hidden -params 1 celorga-structure %{
    evaluate-commands -draft %{
        execute-keys '%'
        echo -to-file %sh{ printf '%s' "${TMPDIR:-/tmp}/celorga-struct-$kak_session" } -- %val{selection}
    }
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        in=${TMPDIR:-/tmp}/celorga-struct-$kak_session
        out=$in.out
        if ! pos=$(CELORGA_LANG=$kak_opt_celorga_lang "$kak_opt_celorga_dir/celorga-structure.sh" \
                       "$1" "$kak_cursor_line" "$in" "$out" 2>&1); then
            rm -f "$in" "$out"
            printf 'fail %s\n' "$(kq "celorga: $pos")"
            exit
        fi
        # The commands run after this block: the files are removed inside the pipe.
        printf 'execute-keys -draft %s\n' "$(kq "%|cat $(kq "$out"); rm -f $(kq "$in") $(kq "$out")<ret>")"
        echo "select ${pos% *}.${pos#* },${pos% *}.${pos#* }"
        [ "$1" = insert ] && echo 'execute-keys -with-hooks i'
    }
}
