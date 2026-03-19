# Silkscreen fish completion

complete -c silkscreen -n 'test (count (commandline -poc)) -eq 1' -f -a '@ gh: https:// git+ssh:// ./ /' -d "template"

complete -c silkscreen -n 'test (count (commandline -poc)) -eq 2' -f -a "(__silkscreen_project_name)" -d "project name"

complete -c silkscreen -f -l templates-dir -r -d "Override SILKSCREEN_TEMPLATES_DIR" -a "(__fish_complete_directories (commandline -ct))"

complete -c silkscreen -f -l git-server -r -d "Override SILKSCREEN_GIT_SERVER"

complete -c silkscreen -f -l dry-run -d "Print operations without performing them"

complete -c silkscreen -f -l verbose -d "Print extra info about operations"

function __silkscreen_project_name
    set -l cmd (commandline -poc)
    if test (count $cmd) -ge 2
        return
    end
    _fzf_complete --header-lines=1 --preview='echo "Project name: {1}"' -- $cmd
end

function __silkscreen_local_templates
    set -l dir $PWD
    while test $dir != /
        if test -d $dir/Templates
            ls -d $dir/Templates/*/ 2>/dev/null | sed 's|.*/||;s|/$||'
            return
        end
        set dir (dirname $dir)
    end
end

complete -c silkscreen -n '__fish_seen_subcommand_from @; and test (count (commandline -poc)) -eq 1' -f -a "(__silkscreen_owned_repos)" -d "owned repository"

function __silkscreen_owned_repos
    set -l git_server $SILKSCREEN_GIT_SERVER
    if test -z "$git_server"
        set git_server "https://github.com/$USER"
    end
    set -l org (string replace -r '^https?://' '' -- $git_server)
    echo "$org/"
end
