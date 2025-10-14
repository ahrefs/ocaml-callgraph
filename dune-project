(lang dune 3.16)

(name ocaml-callgraph)

(generate_opam_files true)

(source
 (github koonwen/ocaml-callgraph))

(authors "Koon Wen Lee")

(maintainers "Koon Wen Lee")

(license MIT)

(documentation https://github.com/koonwen/ocaml-callgraph)

(package
 (name ocaml-callgraph)
 (synopsis "Static analysis tool for generating function call graphs in OCaml")
 (description "\
OCaml Call Graph is a static analysis tool that builds function call graphs
from OCaml source code. It analyzes compiled type annotation (.cmt) files to
trace function calls and generates output in multiple formats for visualization.

Features:
- Function-centric analysis: Start from a named function and recursively follow call chain
- Dynamic external library detection: Automatically queries opam switch to detect ALL installed packages
- Configurable filtering of standard library and external dependencies
- Multiple output formats: DOT (Graphviz) and Graph::Easy (human-readable text)
- Clean output separation: Debug logs to stderr, graph output to stdout
- Handles cycles gracefully with visited function tracking

The tool uses compiler-libs for AST traversal and dynamically queries the opam
environment at runtime, making it work with any OCaml project and any external libraries.")
 (depends
  (ocaml (>= 4.14))
  (dune (>= 3.16)))
 (tags
  ("static analysis" "call graph" "visualization" "ocaml" "compiler" "ast")))

; See the complete stanza docs at https://dune.readthedocs.io/en/stable/reference/dune-project/index.html
