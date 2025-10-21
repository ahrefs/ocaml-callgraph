# Emacs Integration for OCaml Call Graph

This package provides interactive call graph visualization in Emacs with jump-to-definition support.

## Features

- **ASCII art rendering** - Beautiful box-and-arrow graphs rendered with `graph-easy`
- **Interactive graph viewing** - View call graphs in a special Emacs buffer
- **Click to jump** - Click on any function name to jump to its definition
- **Keyboard navigation** - Press RET on a function to jump to definition
- **Dynamic filtering** - Toggle stdlib/external library filtering with hotkeys
- **Graph regeneration** - Refresh the graph after filter changes

## Installation

### Prerequisites

**Required**: Install the `cg` tool:

```bash
cd /path/to/ocaml-callgraph
dune build
dune install  # Installs 'cg' to your opam switch
```

Verify installation:
```bash
which cg  # Should show: ~/.opam/default/bin/cg (or similar)
```

**Optional but recommended**: Install `graph-easy` for ASCII art rendering:

```bash
# Fedora/RHEL
sudo dnf install perl-Graph-Easy

# Debian/Ubuntu
sudo apt-get install libgraph-easy-perl

# macOS
cpan Graph::Easy
```

Without `graph-easy`, graphs will be shown in text format (still interactive!).

### Manual Installation

1. Copy the `emacs` directory to your Emacs config:

```bash
cp -r emacs ~/.emacs.d/ocaml-callgraph
```

2. Add to your `~/.emacs` or `~/.emacs.d/init.el`:

```elisp
(add-to-list 'load-path "~/.emacs.d/ocaml-callgraph")
(require 'ocaml-callgraph)
```

### Using `use-package`

```elisp
(use-package ocaml-callgraph
  :load-path "path/to/ocaml-callgraph/emacs"
  :commands (ocaml-callgraph-generate)
  :config
  ;; Customize defaults
  (setq ocaml-callgraph-filter-stdlib t)
  (setq ocaml-callgraph-filter-external nil))
```

### Configuration

You can customize the following variables:

```elisp
;; Path to the cg executable (default: "cg")
(setq ocaml-callgraph-executable "cg")

;; Or use absolute path if not in PATH
(setq ocaml-callgraph-executable "/path/to/ocaml-callgraph/_build/default/bin/main.exe")

;; Enable ASCII art rendering (default: t)
(setq ocaml-callgraph-use-ascii t)

;; Path to graph-easy executable (default: "graph-easy")
(setq ocaml-callgraph-graph-easy-executable "graph-easy")

;; Filter stdlib by default (default: t)
(setq ocaml-callgraph-filter-stdlib t)

;; Filter external libraries by default (default: nil)
(setq ocaml-callgraph-filter-external nil)
```

## Usage

### Generate a Call Graph

1. Make sure your OCaml code is compiled with `-bin-annot` to generate `.cmt` files:

```bash
ocamlopt -bin-annot -c myfile.ml
# Or use dune (automatically generates .cmt files)
dune build
```

2. In Emacs, open your OCaml source file and place the cursor inside any function

3. Run:

```
M-x ocaml-callgraph-generate RET
```

**That's it!** The function name and CMT file location are automatically inferred.

**Automatic Inference**:
- **Function name**: Detected from the nearest `let` or `let rec` declaration
- **CMT file**: Found by searching the same directory or `_build/default/` (for dune projects)

**Manual Override**: Use `C-u M-x ocaml-callgraph-generate` to manually enter function name and CMT file path

### Navigating the Call Graph

Once the call graph is displayed, you can:

| Key | Action |
|-----|--------|
| **RET** or **mouse-1** | Jump to function definition |
| **g** | Regenerate the graph (refresh) |
| **s** | Toggle stdlib filtering and regenerate |
| **e** | Toggle external library filtering and regenerate |
| **q** | Quit the call graph buffer |

### Example Session

```
1. Open examples/example.ml
2. Move cursor inside the complex_function (anywhere in its body)
3. M-x ocaml-callgraph-generate RET
   (Function name and CMT file are automatically inferred!)

The call graph buffer opens showing beautiful ASCII art:

    +--------------------+
    | complex_function   |
    +--------------------+
      |
      | |
      v v
    +--------------------+     +--------------------+
    |  another_helper    | <-- |   main_function    |
    +--------------------+     +--------------------+
                                 |
                                 v
                               +--------------------+
                               | helper_function    |
                               +--------------------+
                                 |
                                 v
                               +--------------------+
                               |  recursive_func    |
                               +--------------------+

4. Move cursor to any function name (e.g., helper_function)
5. Press RET or click with mouse
6. Emacs jumps to the definition in example.ml at line 3

**Note**: If `graph-easy` is not installed, you'll see the text format instead:

    [ complex_function ] -> [ another_helper ]
    [ complex_function ] -> [ main_function ]
    ...

Both formats are fully interactive!
```

## Interactive Commands

### `ocaml-callgraph-generate`

Main entry point. Automatically infers function name from cursor position and finds the CMT file.

**Automatic mode** (default):
```
M-x ocaml-callgraph-generate
```
Infers function name and CMT file location automatically.

**Manual mode** (with prefix argument):
```
C-u M-x ocaml-callgraph-generate
```
Prompts for function name and CMT file path.

### `ocaml-callgraph-regenerate` (bound to `g`)

Regenerate the current call graph. Useful after changing filter settings.

### `ocaml-callgraph-toggle-stdlib-filter` (bound to `s`)

Toggle filtering of OCaml standard library functions and regenerate the graph.

### `ocaml-callgraph-toggle-external-filter` (bound to `e`)

Toggle filtering of external opam library functions and regenerate the graph.

### `ocaml-callgraph-jump-to-definition` (bound to `RET`)

Jump to the definition of the function at point.

## How It Works

1. **Infer function name**: Searches forward from buffer start for `let` declarations, finds the one containing the cursor
2. **Find CMT file**: Searches same directory as `.ml` file, then `_build/default/` recursively
3. **Generate graph**: Runs `cg --format grapheasy --emit-locations function_name file.cmt`
4. **Parse locations**: Extracts function location metadata from stderr
5. **Render ASCII art**: Pipes Graph::Easy format through `graph-easy` for beautiful output
6. **Display graph**: Shows the rendered graph in a special buffer
7. **Make clickable**: Adds text properties to function names with location info
8. **Jump on click**: Opens the source file and navigates to the exact line/column

## Workflow Integration

### With `dune`

If you're using dune, CMT files are generated automatically:

```bash
dune build
```

Then in Emacs:
```
# Open your .ml file
C-x C-f src/myfile.ml

# Place cursor inside a function
# Run call graph (automatically finds _build/default/src/myfile.cmt)
M-x ocaml-callgraph-generate
```

### Quick Access Keybinding

Add a keybinding for quick access:

```elisp
(global-set-key (kbd "C-c g") 'ocaml-callgraph-generate)
```

### Integration with `tuareg-mode` or `caml-mode`

```elisp
(with-eval-after-load 'tuareg
  (define-key tuareg-mode-map (kbd "C-c C-g") 'ocaml-callgraph-generate))
```

## Troubleshooting

### "No location information for function: X"

This means the function was not found in the current `.cmt` file. Possible reasons:

1. The function is from another file (cross-file calls show up but have no location info)
2. The function is from an external library
3. The CMT file doesn't contain the function definition

### "Failed to generate call graph"

Check that:
1. The `cg` executable is in your PATH or `ocaml-callgraph-executable` is set correctly
2. The CMT file exists and was generated with `-bin-annot`
3. The function name is spelled correctly

### Testing the installation

Run the test script from the repository root:

```bash
cd /path/to/ocaml-callgraph
emacs --batch -l emacs/test-emacs-integration.el
```

You should see:
```
✓ All tests completed successfully!
```

## Advanced Usage

### Programmatic Use

You can call the functions programmatically:

```elisp
;; Generate a call graph programmatically
(ocaml-callgraph-generate "my_function" "/path/to/file.cmt")

;; Parse locations from stderr output
(let ((locations (ocaml-callgraph--parse-locations stderr-text)))
  (dolist (loc locations)
    (message "Function %s at %s:%d:%d"
             (car loc)
             (nth 0 (cdr loc))
             (nth 1 (cdr loc))
             (nth 2 (cdr loc)))))
```

### Custom Filters

You can temporarily override filters:

```elisp
(let ((ocaml-callgraph-filter-stdlib nil)
      (ocaml-callgraph-filter-external t))
  (ocaml-callgraph-generate "my_function" "file.cmt"))
```

## Limitations

- **Single file analysis**: The tool analyzes one CMT file at a time
- **No cross-file jumps**: Functions from other files appear in the graph but don't have location info
- **Graph::Easy format only**: The interactive viewer uses Graph::Easy text format (works best for simple graphs)

For complex graphs with many cycles, consider using the DOT format directly:

```bash
cg --format dot function_name file.cmt | dot -Tpng > graph.png
```

## Future Enhancements

Potential improvements:

- Multi-file project analysis
- Integration with `merlin` for better cross-file support
- ASCII art rendering within Emacs
- Graph visualization using graphviz in Emacs
- History navigation (back/forward through jumps)
- Search functionality in the graph

## License

MIT License - see LICENSE file for details.
