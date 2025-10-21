# OCaml Call Graph Examples

This directory contains example OCaml files demonstrating different types of function calls that can be analyzed by the `cg` tool.

## Examples

### 1. `example.ml` - Basic Example
Simple example showing local function calls and recursion.

### 2. `library_example.ml` - Standard Library Calls
Demonstrates:
- **Local function calls**: Functions defined in the same file calling each other
- **Standard library calls**: Functions from `List`, `String`, `Printf` modules
- **Mixed calls**: Functions that combine both local and stdlib calls

Key functions:
- `local_func1`, `local_func2` - Simple local functions
- `caller_of_locals` - Calls only local functions
- `caller_of_stdlib` - Calls only stdlib functions (`List.length`, `List.filter`, `List.map`, `String.concat`, `Printf.printf`)
- `mixed_caller` - Combines local and stdlib calls

### 3. `external_example.ml` - External Library Calls
Demonstrates:
- **External library calls**: Functions from the `Str` library (regular expressions)
- **Standard library calls**: Functions from `String`, `List`, `Printf` modules
- **Local function calls**: Helper functions defined in the same file
- **Complex call chains**: Multiple levels of function calls

Key functions:
- `is_valid_email` - Uses `Str.regexp` and `Str.string_match` to validate email format
- `extract_domain` - Uses multiple `Str` functions (`search_forward`, `string_after`)
- `sanitize_email` - Combines local, stdlib, and external library calls
- `process_email_list` - Top-level function demonstrating full call chain

External library used:
- **Str**: OCaml's regular expression library for pattern matching

## Building

Build all examples:
```bash
dune build
```

CMT files will be generated in `_build/default/examples/.examples.objs/byte/`

## Usage Examples

### Generate call graph for external library example

Full graph (including stdlib and external):
```bash
cg process_email_list _build/default/examples/.examples.objs/byte/external_example.cmt
```

Filter out stdlib functions:
```bash
cg --no-stdlib sanitize_email _build/default/examples/.examples.objs/byte/external_example.cmt
```

Generate ASCII visualization:
```bash
cg --format grapheasy --no-stdlib sanitize_email \
  _build/default/examples/.examples.objs/byte/external_example.cmt | graph-easy
```

### Generate call graph for library example

Show all calls:
```bash
cg mixed_caller _build/default/examples/.examples.objs/byte/library_example.cmt
```

Filter stdlib:
```bash
cg --no-stdlib mixed_caller _build/default/examples/.examples.objs/byte/library_example.cmt
```

## Filtering Options

The `cg` tool provides filtering options to focus on different types of calls:

- `--no-stdlib`: Filter out OCaml standard library functions (List, String, Printf, etc.)
- `--no-external`: Filter out external library functions (like Str, Unix, etc.)
- Both options can be combined to show only local function calls

This is useful for:
- Focusing on your own code without stdlib noise
- Understanding which external dependencies a function relies on
- Analyzing call chains within your project
