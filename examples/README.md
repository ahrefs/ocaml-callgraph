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

# Generate Graph::Easy text format files
make grapheasy

# Generate ASCII art from Graph::Easy files (requires graph-easy tool)
make ascii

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

### Output Formats

The tool supports multiple output formats:

```bash
# DOT format (default) - for graphviz
cg my_function file.cmt > graph.dot

# Graph::Easy format - human-readable text
cg --format grapheasy my_function file.cmt > graph.txt
```

Example Graph::Easy output:
```
[ main_function ] -> [ helper_function ]
[ main_function ] -> [ process_data ]
[ process_data ] -> [ helper_function ]
```

### Generate Output with Filtering

```bash
# Graph::Easy text format with only local functions
make grapheasy FILTER='--no-stdlib --no-external'

# ASCII art with only local functions
make ascii FILTER='--no-stdlib --no-external'

# PNG with only local functions
make images FILTER='--no-stdlib --no-external'

# SVG without stdlib
make svg FILTER=--no-stdlib
```

## Example Output

After running the various targets, you'll have:

### DOT Format (`make graphs`)
- `example.dot` - Call graph starting from `complex_function`
- `external_example.dot` - Call graph starting from `main_caller`
- `library_example.dot` - Call graph starting from `mixed_caller`

### Graph::Easy Format (`make grapheasy`)
- `example.txt` - Human-readable text format
- `external_example.txt` - Can be edited with any text editor
- `library_example.txt` - Ready for conversion to ASCII art

### ASCII Art (`make ascii`)
- `example.ascii` - Box-and-arrow visualization
- `external_example.ascii` - Rendered ASCII art
- `library_example.ascii` - No external tools needed to view!

## Viewing Graphs

### ASCII Art (Works best for simple graphs!)

```bash
# Just cat the file - no tools needed!
make ascii
cat example.ascii
```

Example output (for simple graphs):
```
+----------------+     +------------------+     +---------------+
| another_helper | <-- | complex_function | --> | simple_caller |
+----------------+     +------------------+     +---------------+
```

**Important**: Graph::Easy's ASCII layouter works best for simple, relatively linear call graphs. For complex graphs with many cycles and interconnections (like recursive functions), the layouter may give up and not render all nodes/edges. You'll see warnings like:

```
Warning: Layouter could only place 6 nodes/9 edges out of 6/10 - giving up
```

For complex graphs, use DOT format with Graphviz instead:
```bash
make images  # Generate PNG files from DOT format
```

### Graph::Easy Text Format

```bash
# Human-readable text format
make grapheasy
cat example.txt

# Convert to other formats (if graph-easy is installed)
graph-easy example.txt --as boxart     # ASCII art
graph-easy example.txt --as svg        # SVG
graph-easy example.txt --as html       # HTML
```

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
- `make grapheasy` - Generate Graph::Easy text format files
- `make ascii` - Generate ASCII art from Graph::Easy files
- `make images` - Generate PNG images from DOT files
- `make svg` - Generate SVG images from DOT files
- `make clean` - Remove all generated files
- `make info` - Show what files would be generated

## Installation Notes

For ASCII art generation, install Graph::Easy:
```bash
# Debian/Ubuntu
sudo apt-get install libgraph-easy-perl

# Fedora/RHEL
sudo dnf install perl-Graph-Easy

# macOS
cpan Graph::Easy

# Or using cpanm
cpanm Graph::Easy
```

The Makefile gracefully falls back to plain text format if graph-easy is not installed.

## Graph Complexity and Visualization

**For simple call graphs** (few functions, mostly linear flow):
- Graph::Easy ASCII art works great
- Clean, readable terminal output
- Example: `library_example` has simple structure and renders well

**For complex call graphs** (many cycles, recursive functions, dense interconnections):
- Graph::Easy may fail to layout all nodes/edges
- Use DOT format with Graphviz instead:
  ```bash
  make images  # Generates PNG files
  make svg     # Generates SVG files
  ```
- Graphviz handles complex graphs much better

**Recommendation**: Try Graph::Easy first for quick terminal viewing. If you see layout warnings or missing edges, switch to Graphviz.