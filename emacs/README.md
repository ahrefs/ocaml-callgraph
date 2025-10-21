# OCaml Call Graph - Emacs Integration

This directory contains the Emacs integration for the OCaml Call Graph tool.

## Files

- **`ocaml-callgraph.el`** - Main Emacs Lisp package (330 lines)
  - Interactive call graph viewer
  - Location parsing and jump-to-definition
  - Dynamic filtering support
  - Full major mode with keybindings

- **`test-emacs-integration.el`** - Automated test suite
  - Tests location parsing
  - Tests command building
  - Run with: `emacs --batch -l test-emacs-integration.el`

- **`EMACS.md`** - Complete documentation
  - Installation instructions
  - Usage examples
  - Keybinding reference
  - Troubleshooting guide
  - Advanced usage

- **`EMACS_QUICKSTART.md`** - Quick start guide
  - 1-minute setup
  - Example workflow
  - Common issues

## Installation

```bash
# Copy this directory to your Emacs config
cp -r emacs ~/.emacs.d/ocaml-callgraph
```

Add to `~/.emacs.d/init.el`:
```elisp
(add-to-list 'load-path "~/.emacs.d/ocaml-callgraph")
(require 'ocaml-callgraph)
(global-set-key (kbd "C-c g") 'ocaml-callgraph-generate)
```

## Quick Usage

1. Compile OCaml code with `-bin-annot`:
   ```bash
   ocamlopt -bin-annot -c myfile.ml
   # Or use dune: dune build
   ```

2. In Emacs, open your .ml file and place cursor inside a function:
   ```
   M-x ocaml-callgraph-generate RET
   ```
   **Function name and CMT file are automatically inferred!**

3. Click or press RET on any function name to jump to its definition!

4. **Manual mode**: Use `C-u M-x ocaml-callgraph-generate` to manually specify function and CMT file

## Documentation

- See [EMACS.md](EMACS.md) for complete documentation
- See [EMACS_QUICKSTART.md](EMACS_QUICKSTART.md) for quick start

## Testing

Run from the repository root:
```bash
./demo-emacs-integration.sh
```

Or run tests directly:
```bash
cd /path/to/ocaml-callgraph
emacs --batch -l emacs/test-emacs-integration.el
```

## Features

- ✓ **Automatic inference** - Function name and CMT file detected automatically
- ✓ Interactive call graph viewing in Emacs
- ✓ ASCII art rendering with `graph-easy`
- ✓ Click-to-jump to function definitions
- ✓ Toggle stdlib/external filtering with hotkeys
- ✓ Automatic location tracking from CMT files
- ✓ Full major mode with custom keybindings
- ✓ Works with both DOT and Graph::Easy formats

## License

MIT License - see parent LICENSE file for details.
