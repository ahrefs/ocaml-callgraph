# Emacs Integration Quick Start

## 1-Minute Setup

### Install

```bash
# From the ocaml-callgraph repository
cd /path/to/ocaml-callgraph

# Build and install the tool
dune build
dune install  # Installs 'cg' to your opam switch

# Optional: Install graph-easy for ASCII art (recommended!)
# Fedora: sudo dnf install perl-Graph-Easy
# Ubuntu: sudo apt-get install libgraph-easy-perl
# macOS: cpan Graph::Easy

# Copy the emacs directory to your Emacs config
cp -r emacs ~/.emacs.d/ocaml-callgraph
```

Add to `~/.emacs.d/init.el`:
```elisp
(add-to-list 'load-path "~/.emacs.d/ocaml-callgraph")
(require 'ocaml-callgraph)
(global-set-key (kbd "C-c g") 'ocaml-callgraph-generate)
```

### Use

1. Compile your OCaml code with `-bin-annot`:
   ```bash
   ocamlopt -bin-annot -c myfile.ml  # Generates myfile.cmt
   # Or use dune (automatically generates .cmt files)
   dune build
   ```

2. In Emacs, open your OCaml file and place cursor inside any function:
   ```
   C-c g                    # Or M-x ocaml-callgraph-generate
   ```
   **That's it!** The function name and CMT file are automatically inferred.

   **Manual override**: Use `C-u C-c g` to manually enter function name and CMT file.

3. In the call graph buffer:
   - **Click** or press **RET** on any function name → jumps to definition
   - Press **g** → regenerate graph
   - Press **s** → toggle stdlib filtering
   - Press **e** → toggle external library filtering
   - Press **q** → quit

## Example Workflow

```bash
# Terminal: Build your project
cd my-ocaml-project
dune build
```

```
# Emacs: Open your OCaml file
C-x C-f src/server.ml

# Move cursor inside the process_request function
# (anywhere inside the function body)

# Generate call graph
C-c g

# That's it! The function name (process_request) and CMT file
# (_build/default/src/server.cmt) are automatically inferred.
# Now click on any function in the graph to jump to its definition!
```

## Keybindings in Call Graph Buffer

| Key | Action |
|-----|--------|
| `RET` or `mouse-1` | Jump to function definition |
| `g` | Regenerate graph |
| `s` | Toggle stdlib filter |
| `e` | Toggle external library filter |
| `q` | Quit |

## How Automatic Inference Works

**Function Name**: Searches backward from cursor for the nearest `let` or `let rec` declaration at the beginning of a line. Works with:
- Simple functions: `let foo x = ...`
- Recursive functions: `let rec bar x = ...`
- Functions with underscores: `let process_request data = ...`

**CMT File Location**: Searches in this order:
1. Same directory as the `.ml` file
2. `_build/default/` directory (recursively, for dune projects)

If inference fails, you'll be prompted to enter the information manually.

## Troubleshooting

**Problem**: "Command not found: cg" or "Failed to generate call graph"

**Solution 1**: Install the tool first:
```bash
cd /path/to/ocaml-callgraph
dune install
```

**Solution 2**: Or set the executable path manually:
```elisp
(setq ocaml-callgraph-executable "/path/to/ocaml-callgraph/_build/default/bin/main.exe")
```

**Problem**: "No location information for function X"

**Solution**: The function is from another file or external library. Only functions in the current `.cmt` file have location info.

## Full Documentation

See [EMACS.md](EMACS.md) for complete documentation.
