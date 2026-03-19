package silkscreen

import "core:fmt"
import os "core:os/os2"

General_Error :: enum u32 {
	None,
	Clone_Failed,
	Init_Failed,
}
Error :: union {
	General_Error,
	Parse_Error,
	os.Error,
}

main :: proc() {
	setup_options()

	ref := get_templ_ref(opts.template)
	if opts.verbose do fmt.println(ref)

	obtain_template(&ref)

	if opts.verbose do fmt.println("------------")

	args: Template_Arguments
	process_args(&args)

	if opts.verbose do fmt.println("------------")

	parse_templates(&args)

	post_hooks()
}

