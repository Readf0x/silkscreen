package silkscreen

import "core:fmt"
import "base:runtime"
import os "core:os/os2"
import "core:flags"

main :: proc() {
  Options :: struct {
    template: string `args:"pos=0,required"`,
    name: string `args:"pos=1,required"`,
    templates_dir: string,
    path: string
  }
  opts: Options
  switch err in flags.parse(&opts, os.args[1:]) {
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
  if opts.templates_dir == "" {
    opts.templates_dir = os.get_env("SILKSCREEN_TEMPLATES_DIR", context.allocator)
  }
  if opts.path == "" {
    opts.path = opts.name
  }


}

@(private="file")
Help_Message :: 
`Project templating tool

Usage: silkscreen <template> <name> [flags...]
    <template>: Git repo URL, path relative to $SILKSCREEN_TEMPLATES_DIR, or explicit path
    <name>: Project name and default output path

Flags:
    -templates-dir:<path>
        Overrides $SILKSCREEN_TEMPLATES_DIR
`

