package silkscreen

import "base:runtime"
import "core:flags"
import "core:fmt"
import os "core:os/os2"

Options :: struct {
	template: string `args:"pos=0,required"`,
	name: string `args:"pos=1,required"`,
	templates_dir: string,
	git_server: string,
	path: string,
	dry_run: bool,
	verbose: bool,
	default_sep: string,
}
opts: Options

setup_options :: proc() {
	switch err in flags.parse(&opts, os.args[1:], .Unix) {
	case flags.Help_Request:
		fmt.println(Help_Message)
	case flags.Validation_Error:
		fmt.println(err.message)
		os.exit(1)
	case flags.Parse_Error:
		fmt.println(err.message)
		os.exit(1)
	case flags.Open_File_Error:
		assert(false, "unreachable")
	}
	if len(opts.templates_dir) == 0 {
		opts.templates_dir =
			os.lookup_env("SILKSCREEN_TEMPLATES_DIR", context.allocator) or_else
			fmt.aprintf("%s/Templates", os.get_env("HOME", context.allocator))
	}
	if len(opts.git_server) == 0 {
		opts.git_server =
			os.lookup_env("SILKSCREEN_GIT_SERVER", context.allocator) or_else
			fmt.aprintf("https://github.com/%s", os.get_env("USER", context.allocator))
	}
	if len(opts.path) == 0 {
		opts.path = opts.name
	}
	if len(opts.default_sep) == 0 {
		opts.default_sep = ", "
	}
	if opts.dry_run do opts.verbose = true
	when ODIN_DEBUG {
		opts.verbose = true
		fmt.println(opts)
	}
}

@(private="file")
Help_Message :: 
`Project templating tool

Usage: silkscreen <template> <name> [flags...]
    <template>: Reference to template, can be:
        - git repo URI: 'https://gitserver.com/repo', 'git+ssh://git@gitserver.com/repo'
        - flake-style GitHub reference: 'gh:name/repo'
        - explicit path: './path/to/template', '/path/to/template'
        - path inside configured folder (lacks leading forward slash): 'path/to/template'
            where the configured folder is '$SILKSCREEN_TEMPLATES_DIR'
        - or, a special handler for repos you own: '@repo_name'
            where @ is replaced by '$SILKSCREEN_GIT_SERVER/'
    <name>: Project name and default output path

Flags:
    --templates-dir:<path>
        Overrides $SILKSCREEN_TEMPLATES_DIR
    --git-server:<path>
        Overrides $SILKSCREEN_GIT_SERVER
    --dry-run
        prints operations without performing them (enables verbose)
    --verbose
        prints extra info about operations
`

