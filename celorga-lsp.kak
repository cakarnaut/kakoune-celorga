# celorga-lsp (npm package celorga; the old name org2-lsp still works), through
# kak-lsp. The project root is the .git/.hg directory when there is one, else the
# file's directory; celorga-lsp scans the root recursively.
# Without kak-lsp installed, nothing happens.
hook -group lsp-filetype-org2 global BufSetOption filetype=org2 %{
    try %{
        set-option buffer lsp_servers %{
            [celorga-lsp]
            command = "celorga-lsp"
            root_globs = [".git", ".hg"]
        }
    }
}

hook global WinSetOption filetype=org2 %{
    try %{ lsp-enable-window }
}
