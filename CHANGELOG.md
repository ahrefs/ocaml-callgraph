# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

### Added

#### Emacs Integration (NEW!)
- **Interactive call graph viewer** in `emacs/` directory
  - `ocaml-callgraph.el` - Full Emacs package (330 lines)
  - View call graphs in Emacs buffer with clickable function names
  - Jump to function definitions with mouse click or RET key
  - Toggle stdlib/external library filtering with hotkeys (`s`, `e`)
  - Regenerate graphs on demand with `g` key
  - Automatic location tracking for jump-to-definition
  - Comprehensive documentation in `emacs/EMACS.md` and `emacs/EMACS_QUICKSTART.md`
  - Automated test suite in `emacs/test-emacs-integration.el`
  - Demo script in `demo-emacs-integration.sh`

#### Location Metadata
- **`--emit-locations` flag**: Outputs function source locations to stderr
  - Format: `function_name:file:line:col`
  - Enables editor integration for jump-to-definition
  - Separated to stderr so it doesn't interfere with graph output
  - Automatically captures location from typed AST during analysis

#### Graph::Easy Format Improvements
- **Flow direction control**: Graphs now flow from top to bottom (`graph {flow: south;}`)
- **Starting node annotation**: The initial function is marked with `rank: 0` for better layout
- **Documentation of limitations**: Clear warnings about Graph::Easy's ASCII layouter failing on complex graphs with cycles

### Documentation

- Added `EMACS.md` - Complete Emacs integration documentation
- Added `EMACS_QUICKSTART.md` - Quick start guide for Emacs users
- Added `demo-emacs-integration.sh` - Interactive demo script
- Added `test-emacs-integration.el` - Automated tests for Emacs package
- Updated `README.md` with Emacs integration section
- Updated `TOOLS_COMPARISON.md` with location metadata and output format recommendations
- Updated `examples/README.md` with Graph::Easy complexity warnings

### Testing

- Emacs package loads without errors
- Location parsing works correctly
- Command building with filters tested
- Full integration demo passes all tests
- Location capture verified against source files

## Previous Releases

### Initial Release

- Function-centric call graph analysis
- Dynamic opam package detection
- Configurable filtering (--no-stdlib, --no-external)
- Multiple output formats (DOT, Graph::Easy)
- Clean stdout/stderr separation
- Pure compiler-libs implementation
