#===================================================
# celorga -- language of messages, menus and screens
#
#   set-option global celorga_lang tr     # en (default) or tr
#
# Texts live in lang/<lang>.tsv ("key<TAB>text"; English fills in keys a
# translation lacks). They load into hidden options celorga_t_<key>, which
# commands read as %opt{celorga_t_<key>} (or $kak_opt_celorga_t_<key> in
# shell blocks). Scripts get the language as CELORGA_LANG and read the same
# catalog (celorga-lang.sh, celorga-draw.awk). Changing the option reloads
# the texts and the user-mode menus (celorga-define-keys, celorga-keys.kak)
# and redraws the cookie bars; open agenda and focus screens change on
# their next refresh (r).
#===================================================

declare-option -docstring "language of messages, menus and screens: en (default) or tr" \
    str celorga_lang en

define-command -hidden celorga-load-lang %{
    evaluate-commands %sh{
        dir=$kak_opt_celorga_dir/lang
        f=$dir/$kak_opt_celorga_lang.tsv
        [ -f "$f" ] || f=$dir/en.tsv
        awk -F '\t' '
            /^#/ || NF < 2 { next }
            { T[$1] = $2 }
            END {
                for (k in T) {
                    v = T[k]; gsub(/\047/, "\047\047", v)
                    printf "declare-option -hidden str celorga_t_%s\n", k
                    printf "set-option global celorga_t_%s \047%s\047\n", k, v
                }
            }' "$dir/en.tsv" "$f"
    }
    # Menus are defined by celorga-keys.kak, which loads after this file and
    # calls celorga-define-keys itself the first time.
    try %{ celorga-define-keys }
    # cookie bars show the percentage in the language (celorga-highlighter.kak)
    try %{ evaluate-commands -buffer * %{ set-option buffer celorga_cookie_bars_ts -1 } }
}

hook global GlobalSetOption celorga_lang=.* celorga-load-lang
celorga-load-lang
