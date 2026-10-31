#===================================================
# celorga -- outline (Emacs org-goto; Doom SPC m . / SPC m g g)
#
# Kakoune has no folding; instead, the buffer's list of headings. The list
# is made from the source BUFFER (unsaved changes show, line numbers match
# the buffer). The lines are the headings themselves: giallo shows them in
# org colors. The text is made in celorga-outline.sh (tests/outline-test.sh).
#   <ret>    go to the heading
#   <tab>    hide / show the subheadings (" …" = some are hidden)
#   <s-tab>  level cycle: 1 -> 2 -> 3 -> all (like Emacs S-TAB)
#   r / q    refresh / close
# Digits are left unmapped on purpose: Kakoune needs them as counts (5g, 3j).
#===================================================

declare-option -hidden str celorga_outline_src
declare-option -hidden int celorga_outline_depth
declare-option -hidden str celorga_outline_closed
declare-option -hidden str-list celorga_outline_targets
declare-option -hidden int celorga_outline_line
declare-option -hidden int celorga_outline_target

define-command celorga-outline -docstring "celorga: outline (list of headings)" %{
    set-option global celorga_outline_src %val{bufname}
    set-option global celorga_outline_depth 0
    set-option global celorga_outline_closed ''
    celorga-outline-render %val{cursor_line}
}

# Parameter: a line in the source buffer; the list cursor goes to the heading containing it.
define-command -hidden -params 1 celorga-outline-render %{
    evaluate-commands -buffer %opt{celorga_outline_src} -draft %{
        execute-keys '%'
        echo -to-file %sh{ printf '%s' "${TMPDIR:-/tmp}/celorga-outline-$kak_session" } -- %val{selection}
    }
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        in=${TMPDIR:-/tmp}/celorga-outline-$kak_session
        out=$in.out
        if ! cmds=$(CELORGA_LANG=$kak_opt_celorga_lang "$kak_opt_celorga_dir/celorga-outline.sh" "$in" "$1" \
                        "$kak_opt_celorga_outline_depth" "$kak_opt_celorga_outline_closed" "$out" 2>&1); then
            rm -f "$in" "$out"
            printf 'fail %s\n' "$(kq "celorga outline: $cmds")"
            exit
        fi
        echo 'edit -scratch *celorga-outline*'
        echo 'set-option buffer readonly false'
        printf 'execute-keys -draft %s\n' "$(kq "%|cat $(kq "$out"); rm -f $(kq "$in") $(kq "$out")<ret>")"
        printf '%s\n' "$cmds"
        echo 'set-option buffer readonly true'
    }
    celorga-scratch-colors
    select "%opt{celorga_outline_line}.1,%opt{celorga_outline_line}.1"
}

hook global BufCreate \*celorga-outline\* %{
    map buffer normal <ret>   ': celorga-outline-goto<ret>'
    map buffer normal <tab>   ': celorga-outline-toggle<ret>'
    map buffer normal <s-tab> ': celorga-outline-cycle<ret>'
    map buffer normal r       ': celorga-outline-refresh<ret>'
    map buffer normal q       ': delete-buffer<ret>'
}

# List line -> source line number (fail if none).
define-command -hidden celorga-outline-select %{
    evaluate-commands %sh{
        eval "set -- $kak_quoted_opt_celorga_outline_targets"
        [ "$#" -gt 0 ] && [ "$kak_cursor_line" -le "$#" ] ||
            { printf "fail '%s'\n" "$(printf '%s' "$kak_opt_celorga_t_outline_no_heading" | sed "s/'/''/g")"; exit; }
        shift $((kak_cursor_line - 1))
        echo "set-option global celorga_outline_target $1"
    }
}

define-command -hidden celorga-outline-goto %{
    celorga-outline-select
    buffer %opt{celorga_outline_src}
    select "%opt{celorga_outline_target}.1,%opt{celorga_outline_target}.1"
    execute-keys vc
}

define-command -hidden celorga-outline-refresh %{
    celorga-outline-select
    celorga-outline-render %opt{celorga_outline_target}
}

define-command -hidden celorga-outline-toggle %{
    celorga-outline-select
    evaluate-commands %sh{
        t=$kak_opt_celorga_outline_target new= found=
        for c in $kak_opt_celorga_outline_closed; do
            if [ "$c" = "$t" ]; then found=1; else new="$new $c"; fi
        done
        [ -n "$found" ] || new="$new $t"
        echo "set-option global celorga_outline_closed '${new# }'"
    }
    celorga-outline-render %opt{celorga_outline_target}
}

# Choosing a level resets what you opened and closed by hand (as in Emacs).
define-command -hidden celorga-outline-cycle %{
    celorga-outline-select
    evaluate-commands %sh{
        case $kak_opt_celorga_outline_depth in 0) d=1 ;; 1) d=2 ;; 2) d=3 ;; *) d=0 ;; esac
        echo "set-option global celorga_outline_depth $d"
        [ "$d" = 0 ] && m=$kak_opt_celorga_t_outline_all || m=$(printf "$kak_opt_celorga_t_outline_depth" "$d")
        printf "echo -markup '{Information}%s'\n" "$(printf '%s' "$m" | sed "s/'/''/g")"
    }
    set-option global celorga_outline_closed ''
    celorga-outline-render %opt{celorga_outline_target}
}
