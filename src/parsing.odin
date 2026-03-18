#+feature dynamic-literals
package silkscreen

import "base:runtime"
import "core:fmt"
import os "core:os/os2"
import "core:strings"
import "core:text/regex"

Parse_Error_Type :: enum u32 {
	Invalid_Args,
	Invalid_Function,
	Invalid_Var,
}
Parse_Error :: struct {
	type: Parse_Error_Type,
	message: string,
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
parse_data :: proc(data: string, args: ^Template_Arguments, allocator := context.allocator) -> (parsed: string, err: Error) {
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
				// Issue(E872): handle double backslash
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

arg_is_list :: proc(arg: union{string, []string}) -> bool {
	#partial switch _ in arg {
	case []string: return true
	}
	return false
}

Functions := map[string]proc(local_args: []string, templ_args: ^Template_Arguments) -> (repl: string, ok: bool) {
	"EXPAND" = proc(local_args: []string, templ_args: ^Template_Arguments) -> (repl: string, ok: bool) {
		if len(local_args) > 2 do return "", false
		ref := templ_args[local_args[0]]
		if ref == nil || !arg_is_list(ref) do return "", false
		return strings.join(ref.([]string), local_args[1]), true
	}
}
