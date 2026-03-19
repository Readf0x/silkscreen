complete -c silkscreen -e

complete -c silkscreen -f -n '__fish_is_nth_token 1' -a '(__silkscreen_template)' -d 'Template'

complete -c silkscreen -l templates-dir -r -F -d 'Templates directory'
complete -c silkscreen -l git-server -r -d 'Git server'
complete -c silkscreen -l path -r -F -d 'Output path'

complete -c silkscreen -l default-sep -r -d 'List separator'
complete -c silkscreen -l dry-run -d 'Print operations without performing them'
complete -c silkscreen -l verbose -d 'Print extra info'
complete -c silkscreen -l no-git-init -d 'Do not initialize a git repo'
complete -c silkscreen -l help -s h -d 'Show help'
complete -c silkscreen -l version -s v -d 'Show version'

function __silkscreen_template
    set -l templates_dir
    if set -q SILKSCREEN_TEMPLATES_DIR[1]
        and test -d $SILKSCREEN_TEMPLATES_DIR
        set templates_dir $SILKSCREEN_TEMPLATES_DIR
    else if test -d "$HOME/Templates"
        set templates_dir "$HOME/Templates"
    end
    
    set -l cmd (commandline -ct)
    if string match -rq '^~\/' -- $cmd; or string match -rq '^\.?\./' -- $cmd
        __fish_complete_directories $cmd
        return
    end
    
    if test -n "$templates_dir"
        for d in $templates_dir/*
            if test -d "$d" -a -f "$d/silkscreen.sjson"
                string replace -r '.*/' '' -- "$d"
            end
        end
    end
end
