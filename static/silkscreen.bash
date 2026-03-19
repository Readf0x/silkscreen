#!/usr/bin/env bash

__find_silkscreen_templates_dir() {
    local dir="$PWD"
    while [[ "$dir" != "/" ]]; do
        if [[ -d "$dir/Templates" ]]; then
            echo "$dir/Templates"
            return 0
        fi
        dir="$(dirname "$dir")"
    done
    return 1
}

_silkscreen_completions() {
    local cur prev opts
    COMPREPLY=()
    cur="${COMP_WORDS[COMP_CWORD]}"
    prev="${COMP_WORDS[COMP_CWORD-1]}"

    opts="--templates-dir: --git-server: --dry-run --verbose"

    case "${prev}" in
        silkscreen)
            case "${cur}" in
                -*)
                    COMPREPLY=( $(compgen -W "${opts}" -- ${cur}) )
                    ;;
                @*)
                    local git_server="${SILKSCREEN_GIT_SERVER:-https://github.com/${USER}}"
                    local repos="${git_server##*://}/"
                    COMPREPLY=( $(compgen -P "@" -W "${repos}" -- ${cur#@}) )
                    ;;
                gh:*)
                    COMPREPLY=( $(compgen -P "gh:" -- ${cur#gh:} -S "/") )
                    ;;
                https://*|http://*)
                    COMPREPLY=( $(compgen -W "${cur}" -- ${cur}) )
                    compopt +o default
                    ;;
                git+ssh://*)
                    COMPREPLY=( $(compgen -W "${cur}" -- ${cur}) )
                    compopt +o default
                    ;;
                /*)
                    COMPREPLY=( $(compgen -f -- ${cur}) )
                    ;;
                ./*|./*/*|./*/*/*)
                    COMPREPLY=( $(compgen -f -- ${cur}) )
                    ;;
                *)
                    local templates_dir
                    if templates_dir=$(__find_silkscreen_templates_dir); then
                        local local_templates=$(ls -d "${templates_dir}"/*/ 2>/dev/null | sed "s|.*/||;s|/\$||")
                        COMPREPLY=( $(compgen -W "${local_templates}" -- ${cur}) )
                    fi
                    COMPREPLY+=( $(compgen -W "@ gh: https:// git+ssh:// ./ /" -- ${cur}) )
                    ;;
            esac
            return 0
            ;;
        --templates-dir|--git-server)
            compopt -o default
            return 0
            ;;
    esac
}

complete -F _silkscreen_completions silkscreen
