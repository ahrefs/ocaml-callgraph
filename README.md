# OCaml Call Graph

Static analysis tool for generating function call graphs from OCaml source code.

This tool analyzes compiled type annotation (`.cmt`) files to trace function calls and generates graphviz-compatible DOT output for visualization.

## Features

- **Function-centric analysis**: Start from a named function and recursively follow the call chain
- **Dynamic external library detection**: Automatically queries opam switch to detect ALL installed packages
- **Configurable filtering** of standard library and external dependencies
- **Clean output separation**: Debug logs to stderr, DOT graph to stdout
- **DOT format output** for easy visualization with graphviz
- **Pure compiler-libs implementation** - minimal dependencies

## Installation

```bash
# Clone the repository
git clone https://github.com/koonwen/ocaml-callgraph.git
cd ocaml-callgraph

# Build with dune
dune build

# Install binaries (optional)
dune install
```

## Quick Start

### 1. Compile Your OCaml Code with Type Annotations

```bash
ocamlopt -bin-annot -c myfile.ml
```

This generates `myfile.cmt` which contains the typed AST needed for analysis.

### 2. Generate a Call Graph

```bash
# Basic usage - analyze one function
dune exec -- cg my_function myfile.cmt > graph.dot

# Filter out stdlib functions for cleaner output
dune exec -- cg --no-stdlib my_function myfile.cmt > graph.dot

# Show only local functions (exclude stdlib and external libraries)
dune exec -- cg --no-stdlib --no-external my_function myfile.cmt > graph.dot

# Pipe directly to graphviz (debug logs go to stderr)
dune exec -- cg --no-stdlib my_function myfile.cmt 2>/dev/null | dot -Tpng > graph.png
```

### 3. Visualize the Graph

```bash
# Generate PNG
dot -Tpng graph.dot -o graph.png

# Generate SVG
dot -Tsvg graph.dot -o graph.svg

# View directly (Linux)
xdg-open graph.png

# Or use online viewers
# https://dreampuf.github.io/GraphvizOnline/
# https://edotor.net/
```

## Usage

The `cg` tool performs function-centric call graph analysis:

```bash
cg [OPTIONS] <function_name> <file.cmt>

Options:
  --no-stdlib    Exclude Stdlib.* functions (List.map, Printf.printf, +, -, etc.)
  --no-external  Exclude external opam packages (dynamically detected from opam switch)
  --help, -h     Show help message
```

**Features**:
- Starts from a named function and recursively follows call chain
- **Dynamic opam package detection**: Queries your opam switch to detect ALL external libraries
- Configurable filtering to remove noise from stdlib and external packages
- Separate debug output (stderr) doesn't pollute graph (stdout)
- Handles cycles gracefully with visited function tracking
- Perfect for piping to graphviz

**Example**:
```bash
# Analyze 'process_request' function, show only local calls
cg --no-stdlib --no-external process_request server.cmt | dot -Tpng > graph.png
```

## Examples

The `examples/` directory contains sample OCaml files demonstrating various use cases:

```bash
cd examples

# Build examples and generate graphs
make graphs

# Generate PNG images
make images

# Generate only local function graphs
make graphs FILTER='--no-stdlib --no-external'

# See all options
make help
```

See [examples/README.md](examples/README.md) for detailed examples.

## How It Works

The tool uses OCaml's compiler-libs to analyze typed AST:

1. **Query opam switch** to get list of installed packages (cached on first use)
2. **Read .cmt files** using `Cmt_format.read_cmt`
3. **Find the starting function** in the typed AST
4. **Traverse typed AST** (`Typedtree`) to extract function calls
5. **Pattern match on function calls** (`Texp_apply`)
6. **Extract function paths** using `Path.name`
7. **Classify each function** as local, stdlib, or external (using opam package list)
8. **Recursively process callees** (with cycle detection)
9. **Output call graph** as DOT format

## Filtering Behavior

The `--no-stdlib` and `--no-external` flags help focus on relevant code:

### Stdlib Functions
Functions from OCaml's standard library (always have `Stdlib.` prefix):
- `Stdlib.List.map`
- `Stdlib.Printf.printf`
- `Stdlib.+`, `Stdlib.-`, `Stdlib.*` (operators)

### External Library Functions
Functions from opam packages (dynamically detected by querying `opam list --installed`):
- `Base.List.map`
- `Lwt.bind`
- `Yojson.Basic.from_string`
- `Core.String.split`
- Any other package installed in your current opam switch

### Local Functions
Functions defined in your `.cmt` file:
- `my_helper`
- `process_data`
- `handle_request`


## Requirements

- OCaml >= 4.14
- Dune >= 3.16
- opam (for dynamic external library detection)
- Graphviz (optional, for visualization)

## Contributing

Contributions are welcome! Please feel free to submit issues or pull requests.

## License

MIT License - see [LICENSE](LICENSE) file for details.

## Author

Koon Wen Lee

## Links

- **GitHub**: https://github.com/koonwen/ocaml-callgraph
- **Examples**: [examples/README.md](examples/README.md)
