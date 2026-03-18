#+feature dynamic-literals
package silkscreen

import "base:runtime"
import "core:encoding/json"
import "core:flags"
import "core:fmt"
import "core:io"
import vmem "core:mem/virtual"
import os "core:os/os2"
import "core:strings"
import "core:text/regex"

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
main :: proc() {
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

	ref := get_templ_ref(opts.template)
	if opts.verbose do fmt.println(ref)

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
			if opts.verbose do fmt.println(os.exists(opts.path))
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

	if opts.verbose do fmt.println("------------")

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
	args["NAME"] = opts.name
	// if opts.verbose do fmt.println(args)

	for arg, &val in args {
		switch &v in val {
		case string:
			err: Error
			v, err = parse_data(v, args)
		case []string:
			for str, i in v {
				err: Error
				v[i], err = parse_data(str, args)
			}
		}
		if opts.verbose do fmt.printfln("%s => `%v`", arg, val)
	}

	if opts.verbose do fmt.println("------------")

	{
		file_arena: vmem.Arena
		vmem_err := vmem.arena_init_growing(&file_arena)
		ensure(vmem_err == nil)
		file_alloc := vmem.arena_allocator(&file_arena)
		files, _ := os.read_directory_by_path(opts.path, 0, context.allocator)

		context.allocator = file_alloc
		for file in files {
			if strings.has_suffix(file.name, ".stencil") {
				contents, os_err := os.read_entire_file(file.fullpath, context.allocator)
				if os_err != os.General_Error.None {
					fmt.println(os_err)
					continue
				}
				os_err = os.remove(file.fullpath)
				if os_err != os.General_Error.None {
					fmt.println(os_err)
					continue
				}
				parsed, err := parse_data(transmute (string) contents, args)
				if err != nil {
					switch e in err {
					case Parse_Error:
						fmt.println(e.message)
					case General_Error:
						fmt.println(e)
					case os.Error:
						fmt.println(e)
					}
					continue
				}
				os_err = os.write_entire_file(
					strings.trim_suffix(file.fullpath, ".stencil"),
					parsed,
					file.mode,
				)
				if os_err != os.General_Error.None {
					fmt.println(os_err)
					continue
				}
				vmem.arena_free_all(&file_arena)
			}
		}

		vmem.arena_destroy(&file_arena)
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
Parse_Error_Type :: enum u32 {
	Invalid_Args,
	Invalid_Function,
	Invalid_Var,
}
Parse_Error :: struct {
	type: Parse_Error_Type,
	message: string,
}
Error :: union {
	General_Error,
	Parse_Error,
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
@require_results
get_templ_ref :: proc(tstr: string) -> Template_Reference {
	for prefix, i in prefices do if strings.has_prefix(tstr, prefix.prefix) {
		if prefix.type == .Path || prefix.type == .URI {
			return { tstr, prefix.type }
		}
		return { tstr[len(prefix.prefix):], prefix.type }
	}
	return { tstr, .Template_Dir }
}

// this function was AI generated with only minimal changes (removing stupid repetition),
// but it looks ~mostly fine so it can stay unless I feel the need to rewrite it.
parse_function_args :: proc(input: string, allocator := context.allocator) -> []string {
	args := make([dynamic]string, 0, 8)
	i := 0
	is_whitespace :: #force_inline proc(b: byte) -> bool { return b == ' ' || b == '\t' || b == '\n' || b == '\r' }
	for i < len(input) && is_whitespace(input[i]) do i += 1

	for i < len(input) {
		start := i
		if input[i] == '"' || input[i] == '\'' {
			quote := input[i]
			i += 1
			b := strings.builder_make(allocator)
			for i < len(input) && input[i] != quote {
				if input[i] == '\\' && i + 1 < len(input) {
					i += 1
					switch input[i] {
					case '"', '\\', '\'':
						strings.write_byte(&b, input[i])
					case 'n':
						strings.write_byte(&b, '\n')
					case 't':
						strings.write_byte(&b, '\t')
					case:
						strings.write_byte(&b, '\\')
						strings.write_byte(&b, input[i])
					}
				} else {
					strings.write_byte(&b, input[i])
				}
				i += 1
			}
			if i < len(input) do i += 1
			append(&args, strings.to_string(b))
		} else {
			for i < len(input) && !is_whitespace(input[i]) do i += 1
			append(&args, input[start:i])
		}
		for i < len(input) && is_whitespace(input[i]) do i += 1
	}

	return args[:]
}

Replacement :: struct {
	// start and end pos
	pos: [2]int,
	replacement_str: string,
}
parse_data :: proc(data: string, args: Template_Arguments, allocator := context.allocator) -> (parsed: string, err: Error) {
	// /*if context.allocator != allocator do*/ context.allocator = allocator
	it, rgx_err := regex.create_iterator(data, `(\\)?@(\w+)?\{\{\s*(\S.*?)\s*\}\}`, { .Multiline })
	if rgx_err != nil {
		fmt.println("Regex error:", rgx_err)
		os.exit(1)
	}
	replacements := make([dynamic]Replacement, 0, 32)
	for capture, i, ok := regex.match(&it); ok; capture, i, ok = regex.match(&it) {
		switch len(capture.groups) {
		// 0,1 && >4 are impossible
		case 2: // can only be a direct var replacement
			ref := capture.groups[1]
			if opts.verbose do fmt.printfln("var replacement %s => `%v` at %v", ref, args[ref], capture.pos[0])
			switch a in args[ref] {
			case string:
				append(&replacements, Replacement{ capture.pos[0], a })
			case []string:
				append(&replacements, Replacement{ capture.pos[0], strings.join(a, opts.default_sep) })
			}
		case 3: // can either be an escaped var OR a function
			ref := capture.groups[1]
			if len(ref) == 1 && ref[0] == '\\' {
				// capture is escaped
				if opts.verbose do fmt.printfln("escaped capture at %v", capture.pos[0])
				//[TODO] handle double backslash
				// the backslash to the backslash to the thing that's just begun
				append(&replacements, Replacement{ capture.pos[0], capture.groups[0][1:] })
			} else {
				// must be a function
				func_args := parse_function_args(capture.groups[2])
				if opts.verbose do fmt.printfln("function %s called with arguments `%s` at %v", capture.groups[1], func_args, capture.pos[0])
				func := Functions[capture.groups[1]]
				if func == nil do return "", Parse_Error{
					type = .Invalid_Function,
					message = fmt.aprintf("%s does not exist", capture.groups[1])
				}
				repl, ok := func(func_args, args)
				if !ok do return "", Parse_Error{
					type = .Invalid_Args,
					message = fmt.aprintf("`%s` is invalid arguments for %s", capture.groups[2], capture.groups[1])
				}
				append(&replacements, Replacement{
					capture.pos[0],
					repl,
				})
			}
	case 4: // must be an escaped function call
		if opts.verbose do fmt.printfln("escaped capture at %v", capture.pos[0])
		}
	}

	b := strings.builder_make()
	cursor := 0
	for r in replacements {
		strings.write_string(&b, data[cursor:r.pos[0]])
		strings.write_string(&b, r.replacement_str)
		cursor = r.pos[1]
	}
	strings.write_string(&b, data[cursor:])

	return strings.to_string(b), nil
}

Functions := map[string]proc(local_args: []string, templ_args: Template_Arguments) -> (repl: string, ok: bool) {
	"EXPAND" = proc(local_args: []string, templ_args: Template_Arguments) -> (repl: string, ok: bool) {
		if len(local_args) > 2 do return "", false
		ref := templ_args[local_args[0]]
		if ref == nil || !arg_is_list(ref) do return "", false
		return strings.join(ref.([]string), local_args[1]), true
	}
}
