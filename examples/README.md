# Call Graph Examples

This directory contains examples demonstrating the OCaml call graph analysis tool.

## Files

- **example.ml** - Basic example with local functions and recursive calls
- **external_example.ml** - Example using Printf and List functions
- **library_example.ml** - Example demonstrating stdlib function calls

## Building and Generating Graphs

### Prerequisites

- OCaml compiler with `-bin-annot` support
- The call graph tool built in the parent directory
- (Optional) Graphviz `dot` command for visualization

### Quick Start

```bash
# Build the call graph tool first (from parent directory)
cd ..
dune build
cd examples

# Generate DOT files for all examples
make graphs

# Generate PNG images (requires graphviz)
make images

# Generate SVG images (requires graphviz)
make svg

# Clean all generated files
make clean
```

### Filtering Options

Control what appears in the call graph using the `FILTER` variable:

```bash
# Show everything (default)
make graphs

# Exclude standard library functions
make graphs FILTER=--no-stdlib

# Exclude external opam libraries
make graphs FILTER=--no-external

# Show only local functions from the current file
make graphs FILTER='--no-stdlib --no-external'
```

### Generate Images with Filtering

```bash
# PNG with only local functions
make images FILTER='--no-stdlib --no-external'

# SVG without stdlib
make svg FILTER=--no-stdlib
```

## Example Output

After running `make graphs`, you'll have:

- `example.dot` - Call graph starting from `complex_function`
- `external_example.dot` - Call graph starting from `main_caller`
- `library_example.dot` - Call graph starting from `mixed_caller`

## Viewing Graphs

### Using Graphviz

```bash
# View PNG directly
make images
xdg-open example.png  # Linux
open example.png      # macOS

# Generate and view SVG
make svg
firefox library_example.svg
```

### Using Online Viewers

Copy the contents of a `.dot` file to online DOT viewers like:
- https://dreampuf.github.io/GraphvizOnline/
- https://edotor.net/

## Targets

- `make help` - Show all available targets and options
- `make graphs` - Generate DOT files only
- `make images` - Generate PNG images
- `make svg` - Generate SVG images
- `make clean` - Remove all generated files
- `make info` - Show what files would be generated