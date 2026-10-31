#===================================================
# celorga -- dates (Emacs org-schedule / org-deadline / org-time-stamp)
#
# The prompt reads like Emacs': +3, fri, 10-09, 9, tomorrow ... (celorga-date.sh);
# the resolved date shows below while typing.
#   scheduled / deadline: "celorga plan set" (in org files and the agenda).
#     --kind is required although --help does not list it. celorga plan
#     cannot write a time (--date takes YYYY-MM-DD only); a time is refused.
#   active / inactive: a <2026-10-09 Fri> / [...] stamp before the cursor;
#     may carry a time.
#   r: remove the repeater (celorga plan cancel-repeaters): +1d / ++1w / .+1m
#     (habit /4d included) go away from every active stamp of the entry;
#     date, time and warning delay stay. The repeating task becomes a one-off.
#===================================================

declare-option -hidden str celorga_date_kind

# celorga-date-prompt KIND (scheduled | deadline | active | inactive);
# the prompt's title is the catalog's date_<KIND>.
define-command -hidden -params 1 celorga-date-prompt %{
    set-option global celorga_date_kind %arg{1}
    celorga-date-preview ''
    evaluate-commands "prompt -on-change %%{ celorga-date-preview %%val{text} } -on-abort %%{ info } ""%%opt{celorga_t_date_%arg{1}}: "" %%{ info; celorga-date-apply %%val{text} }"
}

define-command -hidden -params 1 celorga-date-preview %{
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        r=$(CELORGA_LANG=$kak_opt_celorga_lang "$kak_opt_celorga_dir/celorga-date.sh" "$1" preview 2>&1) || :
        hint=$kak_opt_celorga_t_date_hint
        case $kak_opt_celorga_date_kind in
            active | inactive) hint="$hint  $kak_opt_celorga_t_date_hint_time" ;;
            *) case $r in *[0-9]:[0-9][0-9]*) r="$r
$kak_opt_celorga_t_date_no_time" ;; esac ;;
        esac
        printf 'info -title %s %s\n' "$(kq "$kak_opt_celorga_date_kind")" "$(kq "$r

$hint")"
    }
}

define-command -hidden -params 1 celorga-date-apply %{
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        r=$(CELORGA_LANG=$kak_opt_celorga_lang "$kak_opt_celorga_dir/celorga-date.sh" "$1" 2>&1) ||
            { printf 'fail %s\n' "$(kq "celorga: $r")"; exit; }
        date=${r%% *}
        time=${r#"$date"}
        time=${time# }
        case $kak_opt_celorga_date_kind in
            scheduled | deadline)
                [ -z "$time" ] || { printf 'fail %s\n' "$(kq "$kak_opt_celorga_t_date_no_time_fail")"; exit; }
                echo celorga-target
                echo "celorga-cli plan set --kind $kak_opt_celorga_date_kind --date $date"
                ;;
            *)
                # Day names in the file are English (celorga's and Emacs' format).
                ts=$(LC_TIME=C date -d "$date" '+%Y-%m-%d %a')${time:+ $time}
                [ "$kak_opt_celorga_date_kind" = active ] && ts="<$ts>" || ts="[$ts]"
                printf "evaluate-commands -save-regs '\"' %%{ set-register dquote %s; execute-keys ';P' }\n" "$(kq "$ts")"
                ;;
        esac
    }
}

# Remove the repeater: first check the entry has one (celorga also succeeds
# without one, with "changed": false) -- otherwise only a message.
define-command celorga-repeat-cancel -docstring "celorga: remove the repeater, turn the task into a one-off" %{
    celorga-target
    evaluate-commands %sh{
        kq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }
        h=$kak_opt_celorga_target_heading
        [ "$h" -gt 0 ] || { printf 'fail %s\n' "$(kq "$kak_opt_celorga_t_no_heading")"; exit; }
        awk -v h="$h" 'NR > h && /^\*+[ \t]/ { exit } NR >= h && /<[0-9][^>]*[.+]?\+[0-9]+[hdwmy][^>]*>/ { found = 1 }
                       END { exit !found }' "$kak_opt_celorga_target_file" ||
            { printf 'echo -markup %s\n' "$(kq "{Information}$kak_opt_celorga_t_no_repeat")"; exit; }
        echo 'celorga-cli plan cancel-repeaters'
        printf 'echo -markup %s\n' "$(kq "{Information}$kak_opt_celorga_t_repeat_cancelled")"
    }
}
