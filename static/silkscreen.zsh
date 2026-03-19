#compdef silkscreen

__find_silkscreen_templates_dir() {
    local dir=$PWD
    while [[ $dir != / ]]; do
        if [[ -d $dir/Templates ]]; then
            echo $dir/Templates
            return 0
        fi
        dir=${dir:h}
    done
    return 1
}

_silkscreen() {
    local -a opts
    opts=(
        '--templates-dir:[override SILKSCREEN_TEMPLATES_DIR]:path:_files -/'
        '--git-server:[override SILKSCREEN_GIT_SERVER]:path'
        '--dry-run[print operations without performing them]'
        '--verbose[print extra info about operations]'
    )

    _arguments -C \
        '1:template:->templates' \
        '2:name:->names' \
        '*::: :->flags'

    case $state in
        templates)
            local -a template_types
            template_types=(
                '@:owned repository'
                'gh::GitHub reference'
                'https::git repository'
                'git+ssh::git repository'
                './:relative path'
                '/:absolute path'
            )
            
            local templates_dir
            if templates_dir=$(__find_silkscreen_templates_dir); then
                local -a local_templates
                local_templates=(${(f)"$(ls -d "${templates_dir}"/*/ 2>/dev/null | sed 's|.*/||;s|/$||')"})
                if ((${#local_templates[@]} > 0)); then
                    _describe -t local 'local template' local_templates
                fi
            fi
            
            _describe -t types 'template type' template_types
            ;;
        names)
            _message "project name"
            ;;
        flags)
            _arguments -C $opts
            ;;
    esac
}

_silkscreen "$@"
