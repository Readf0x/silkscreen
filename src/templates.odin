package silkscreen

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:io"
import vmem "core:mem/virtual"
import os "core:os/os2"
import "core:strings"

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
	{ "../",      .Path },
	{ "./",       .Path },
	{ "/",        .Path },
	{ "~",        .Path },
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

obtain_template :: proc(ref: ^Template_Reference) {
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
}

process_args :: proc(args: ^Template_Arguments) {
	{
		context.allocator = context.temp_allocator
		args_filename := strings.join({opts.path, "/silkscreen.sjson"}, "")
		ensure(os.exists(args_filename), "Improper template: missing silkscreen.sjson")
		args_file, os_err := os.read_entire_file(args_filename, context.allocator)
		ensure(os_err == os.General_Error.None)
		json.unmarshal(args_file, args, .SJSON, runtime.default_allocator())
		os.remove(args_filename)
		free_all(context.temp_allocator)
	}
	args["NAME"] = opts.name
	// if opts.verbose do fmt.println(args)

	parse_args(args)
	args_input(args)
}

parse_args :: proc(args: ^Template_Arguments) {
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
}

parse_templates :: proc(args: ^Template_Arguments) {
	file_arena: vmem.Arena
	vmem_err := vmem.arena_init_growing(&file_arena)
	ensure(vmem_err == nil)

	walk_directory_tree(opts.path, proc(file: os.File_Info, arena: ^vmem.Arena, args: ^Template_Arguments) {
		if strings.has_suffix(file.name, ".stencil") {
			context.allocator = vmem.arena_allocator(arena)
			contents, os_err := os.read_entire_file_from_path(file.fullpath, context.allocator)
			if os_err != os.General_Error.None {
				fmt.println(os_err)
				return
			}
			os_err = os.remove(file.fullpath)
			if os_err != os.General_Error.None {
				fmt.println(os_err)
				return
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
				return
			}
			os_err = os.write_entire_file(
				strings.trim_suffix(file.fullpath, ".stencil"),
				parsed,
				file.mode,
			)
			if os_err != os.General_Error.None {
				fmt.println(os_err)
				return
			}
			vmem.arena_free_all(arena)
		}
	}, &file_arena, args)

	vmem.arena_destroy(&file_arena)
}

walk_directory_tree :: proc(
	path: string,
	callback: proc(file: os.File_Info, arena: ^vmem.Arena, args: ^Template_Arguments),
	arena: ^vmem.Arena,
	args: ^Template_Arguments,
) {
	files, _ := os.read_directory_by_path(path, 0, context.allocator)
	defer delete(files)
	for file in files {
		if file.type == .Directory {
			walk_directory_tree(file.fullpath, callback, arena, args)
		} else {
			callback(file, arena, args)
		}
	}
}

