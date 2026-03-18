package silkscreen

// import vmem "core:mem/virtual"
import "core:encoding/json"
import "core:io"
import "core:text/regex"
import "core:strings"
import "core:fmt"
import "base:runtime"
import os "core:os/os2"
import "core:flags"

main :: proc() {
	Options :: struct {
		template: string `args:"pos=0,required"`,
		name: string `args:"pos=1,required"`,
		templates_dir: string,
		git_server: string,
		path: string,
		dry_run: bool,
		verbose: bool,
	}
	opts: Options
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
	if opts.dry_run do opts.verbose = true
	when ODIN_DEBUG {
		opts.verbose = true
		fmt.println(opts)
	}

	ref := get_templ_ref(opts.template)
	when ODIN_DEBUG do fmt.println(ref)

	git_mode := true
	switch ref.type {
	case .URI:
	case .GitHub:
		ref.ref = strings.join({"https://github.com/", ref.ref}, "")
	case .Custom_Git:
		ref.ref = strings.join({opts.git_server, ref.ref}, "/")
	case .Template_Dir:
		ref.ref = strings.join({opts.templates_dir, ref.ref}, "/")
		fallthrough
	case .Path: git_mode = false
	}
	if opts.verbose {
		if git_mode do fmt.printfln("git clone %s -> %s", ref.ref, opts.path)
		else do fmt.printfln("%s -> %s", ref.ref, opts.path)
	}
	if !opts.dry_run {
		if os.exists(opts.path) {
			contents, os_err := os.read_directory_by_path(opts.path, 1, context.temp_allocator)
			ensure(len(contents) == 0 && os_err == os.General_Error.None, "Directory not empty")
			free_all(context.temp_allocator)
		}
		if git_mode {
			err := git_clone(ref.ref, opts.path)
			if err != .None do os.exit(1) 
		}
		else {
			err := os.copy_directory_all(opts.path, ref.ref)
			if err != os.General_Error.None || err != io.Error.None {
				#partial switch v in err {
				case os.General_Error:
					#partial switch v {
					case .Not_Exist:
						fmt.println(ref.ref, " does not exist")
					case:
						fmt.println("Copy failed:", err)
					}
				case:
					fmt.println("Copy failed:", err)
				}
				when !ODIN_DEBUG {
					os.remove_all(opts.path)
				}
			}
		}
	}

	args: Template_Arguments
	{
		context.allocator = context.temp_allocator
		args_filename := strings.join({opts.path, "/silkscreen.sjson"}, "")
		ensure(os.exists(args_filename), "Improper template: missing silkscreen.sjson")
		args_file, os_err := os.read_entire_file(args_filename, context.allocator)
		ensure(os_err == os.General_Error.None)
		json.unmarshal(args_file, &args, .SJSON, runtime.default_allocator())
		os.remove(args_filename)
		free_all(context.temp_allocator)
	}

	files, _ := os.read_directory_by_path(opts.path, 0, context.allocator)
	for file in files {
		contents, os_err := os.read_entire_file(file.fullpath, context.allocator)
		if os_err != os.General_Error.None {
			fmt.println(os_err)
			continue
		}
		it, rgx_err := regex.create_iterator(cast (string) contents, `(\\)?@(\w+)?\{\{\s*(\S.*?)\s*\}\}`, { .Multiline })
		if rgx_err != nil {
			fmt.println("Regex error:", rgx_err)
			os.exit(1)
		}
		for capture, i, ok := regex.match(&it); ok; capture, i, ok = regex.match(&it) {
			fmt.println(i)
			fmt.println(capture)
		}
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

arg_is_list :: proc(arg: union{string, []string}) -> bool {
	#partial switch _ in arg {
	case []string: return true
	}
	return false
}
git_clone :: proc(uri, out_path: string, allocator := context.temp_allocator) -> Error {
	env := os.environ(allocator) or_return
	process := os.process_start({
		command = { "git", "clone", uri, out_path, "--depth=1" },
		stderr	= os.stderr,
		stdout	= os.stdout,
		env		  = env,
	}) or_return
	state := os.process_wait(process) or_return
	if state.exit_code != 0 do return .Clone_Failed
	assert(os.exists(out_path), "Clone succeeded but path doesn't exist")
	os.remove_all(strings.join({ out_path, "/.git" }, "")) or_return
	return .None
}

General_Error :: enum u32 {
	None,
	Clone_Failed,
}
Error :: union {
	General_Error,
	os.Error,
}

Template_Arguments :: map[string]union{string, []string}

Template_Reference :: struct {
	ref: string,
	type: Template_Type,
}

Template_Type :: enum {
	URI,
	GitHub,
	Custom_Git,
	Path,
	Template_Dir,
}
prefices :: [?]struct{ prefix: string, type: Template_Type }{
	{ "http://",  .URI },
	{ "https://", .URI },
	{ "git+",     .URI },
	{ "gh:",      .GitHub },
	{ "@",        .Custom_Git },
	{ "./",       .Path },
	{ "/",        .Path },
}
get_templ_ref :: proc(tstr: string) -> Template_Reference {
	for prefix, i in prefices do if strings.has_prefix(tstr, prefix.prefix) {
		if prefix.type == .Path do return { tstr, .Path }
		return { tstr[len(prefix.prefix):], prefix.type }
	}
	return { tstr, .Template_Dir }
}

