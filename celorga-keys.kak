#===================================================
# celorga -- keys (the same letters as Doom Emacs' org localleader keys)
#
# Doom's SPC m is the localleader; in Kakoune the user-mode key is <space>.
# Everywhere:
#   <space> a            agenda                 <space> c   capture (t task, n note, j journal)
# In an org file:
#   <ret>                cycle a checkbox / finish a task (DONE), reopen a finished one (TODO);
#                        on a heading without a keyword, move a repeating date on (event)
#   <c-ret>              new item / heading (the terminal must tell Ctrl+Enter apart;
#                        in tmux "set -s extended-keys on")
#   <space> m t          TODO state: t TODO, s IN_PROGRESS, d DONE, k CANCELED
#   <space> m x          check / uncheck a checkbox
#   <space> m d s|d|t|T  schedule / deadline / timestamp / inactive timestamp
#   <space> m d r        remove the repeater (one-off)
#   <space> m s h|l|j|k  subtree: promote / demote, move down / up
#   <space> m A, m s A   archive                <space> m r r, m s r   refile
#   <space> m T          all open TODOs         <space> m . , m g g    outline
#   <space> m F          focus screen           <space> m N           add a note (LOGBOOK)
#   <space> m c e        set effort (Doom's SPC m c is "clock"; no clocking yet)
# The agenda, outline, capture and note screens define their own keys in
# their files (for those buffers only).
# Menu texts follow celorga_lang: celorga-define-keys runs again when it changes.
#===================================================

hook global WinSetOption filetype=org2 %{
    map window normal <ret>   ': celorga-toggle-item<ret>'
    map window normal <c-ret> ': celorga-structure insert<ret>'
    map window insert <c-ret> '<esc>: celorga-structure insert<ret>'
    map window user   m       ': enter-user-mode celorga<ret>' -docstring 'celorga'
    hook -once window WinSetOption filetype=.* %{
        unmap window normal <ret>   ': celorga-toggle-item<ret>'
        unmap window normal <c-ret> ': celorga-structure insert<ret>'
        unmap window insert <c-ret> '<esc>: celorga-structure insert<ret>'
        unmap window user   m       ': enter-user-mode celorga<ret>'
    }
}

declare-user-mode celorga
declare-user-mode celorga-todo
declare-user-mode celorga-date
declare-user-mode celorga-subtree
declare-user-mode celorga-refile
declare-user-mode celorga-goto
declare-user-mode celorga-capture
declare-user-mode celorga-clock

define-command -hidden celorga-define-keys %{
    map global user c ': celorga-capture<ret>'                    -docstring %opt{celorga_t_k_capture}
    map global user a ': celorga-agenda<ret>'                     -docstring %opt{celorga_t_k_agenda}

    map global celorga t ': enter-user-mode celorga-todo<ret>'    -docstring %opt{celorga_t_k_todo}
    map global celorga x ': celorga-checkbox-toggle<ret>'         -docstring %opt{celorga_t_k_checkbox}
    map global celorga d ': enter-user-mode celorga-date<ret>'    -docstring %opt{celorga_t_k_date}
    map global celorga s ': enter-user-mode celorga-subtree<ret>' -docstring %opt{celorga_t_k_subtree}
    map global celorga A ': celorga-archive<ret>'                 -docstring %opt{celorga_t_k_archive}
    map global celorga r ': enter-user-mode celorga-refile<ret>'  -docstring %opt{celorga_t_k_refile}
    map global celorga T ': celorga-todo-list<ret>'               -docstring %opt{celorga_t_k_todo_list}
    map global celorga . ': celorga-outline<ret>'                 -docstring %opt{celorga_t_k_outline}
    map global celorga g ': enter-user-mode celorga-goto<ret>'    -docstring %opt{celorga_t_k_goto}
    map global celorga F ': celorga-focus<ret>'                   -docstring %opt{celorga_t_k_focus}
    map global celorga N ': celorga-note-add<ret>'                -docstring %opt{celorga_t_k_note}
    map global celorga c ': enter-user-mode celorga-clock<ret>'   -docstring %opt{celorga_t_k_clock}
    map global celorga-clock e ': celorga-effort<ret>'            -docstring %opt{celorga_t_k_effort}

    map global celorga-todo t ': celorga-todo set --status todo<ret>'        -docstring 'TODO'
    map global celorga-todo s ': celorga-todo set --status in_progress<ret>' -docstring 'IN_PROGRESS'
    map global celorga-todo d ': celorga-todo set --status done<ret>'        -docstring 'DONE'
    map global celorga-todo k ': celorga-todo set --status canceled<ret>'    -docstring 'CANCELED'

    map global celorga-date s ': celorga-date-prompt scheduled<ret>' -docstring %opt{celorga_t_k_d_scheduled}
    map global celorga-date d ': celorga-date-prompt deadline<ret>'  -docstring %opt{celorga_t_k_d_deadline}
    map global celorga-date t ': celorga-date-prompt active<ret>'    -docstring %opt{celorga_t_k_d_active}
    map global celorga-date T ': celorga-date-prompt inactive<ret>'  -docstring %opt{celorga_t_k_d_inactive}
    map global celorga-date r ': celorga-repeat-cancel<ret>'         -docstring %opt{celorga_t_k_d_cancel}

    map global celorga-subtree h ': celorga-structure promote<ret>' -docstring %opt{celorga_t_k_s_promote}
    map global celorga-subtree l ': celorga-structure demote<ret>'  -docstring %opt{celorga_t_k_s_demote}
    map global celorga-subtree j ': celorga-structure down<ret>'    -docstring %opt{celorga_t_k_s_down}
    map global celorga-subtree k ': celorga-structure up<ret>'      -docstring %opt{celorga_t_k_s_up}
    map global celorga-subtree A ': celorga-archive<ret>'           -docstring %opt{celorga_t_k_archive}
    map global celorga-subtree r ': celorga-refile<ret>'            -docstring %opt{celorga_t_k_refile}

    map global celorga-refile r ': celorga-refile<ret>'   -docstring %opt{celorga_t_k_refile_r}
    map global celorga-goto   g ': celorga-outline<ret>'  -docstring %opt{celorga_t_k_outline}

    map global celorga-capture t ': celorga-capture-open task<ret>'    -docstring %opt{celorga_t_k_c_task}
    map global celorga-capture n ': celorga-capture-open note<ret>'    -docstring %opt{celorga_t_k_c_note}
    map global celorga-capture j ': celorga-capture-open journal<ret>' -docstring %opt{celorga_t_k_c_journal}
}
celorga-define-keys
