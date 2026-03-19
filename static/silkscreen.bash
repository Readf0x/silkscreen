_silkscreen_template() {
    local templates_dir

    if [[ "$cur" == /* || "$cur" == ./* || "$cur" == "~"/* || "$cur" == ../* ]]; then
        local cur_expanded="${cur/#\~/$HOME}"
        COMPREPLY=($(compgen -d -- "$cur_expanded"))
        return
    fi

    if [[ "$cur" == */* ]]; then
        return
    fi

    if [[ -n "$SILKSCREEN_TEMPLATES_DIR" && -d "$SILKSCREEN_TEMPLATES_DIR" ]]; then
        templates_dir="$SILKSCREEN_TEMPLATES_DIR"
    elif [[ -d "$HOME/Templates" ]]; then
        templates_dir="$HOME/Templates"
    fi

    if [[ -n "$templates_dir" ]]; then
        for dir in "$templates_dir"/*/; do
            if [[ -f "${dir}silkscreen.sjson" ]]; then
                COMPREPLY+=("${dir#"$templates_dir/"}")
            fi
        done
    fi

    for dir in */; do
        if [[ -d "$dir" && -f "${dir}silkscreen.sjson" ]]; then
            COMPREPLY+=("${dir%/}")
        fi
    done
}

_silkscreen() {
    local cword cur prev
    COMPREPLY=()
    cword=${COMP_CWORD}
    cur="${COMP_WORDS[cword]}"
    prev="${COMP_WORDS[cword-1]}"

    if [[ $cword -eq 1 ]]; then
        _silkscreen_template
    elif [[ $cword -eq 2 ]]; then
        COMPREPLY=($(compgen -d -- "$cur"))
    else
        case "$prev" in
            --templates-dir|--path)
                COMPREPLY=($(compgen -d -- "$cur"))
                ;;
            --help|-h|--version|-v|--dry-run|--verbose|--no-git-init)
                ;;
            *)
                ;;
        esac
    fi
}

complete -F _silkscreen silkscreen
