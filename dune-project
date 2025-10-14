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
trace function calls and generates graphviz-compatible DOT output for visualization.

Features:
- Recursive call graph traversal starting from a specified function
- Configurable filtering of standard library and external dependencies
- Support for detecting calls across modules
- DOT format output for easy visualization with graphviz
- Separate debug logs (stderr) and graph output (stdout)

The tool provides two implementations:
- A compiler-libs based version for direct CMT analysis
- A prototype using merlin-lib for enhanced IDE-like analysis capabilities")
 (depends
  (ocaml (>= 4.14))
  (dune (>= 3.16)))
 (tags
  ("static analysis" "call graph" "visualization" "ocaml" "compiler" "ast")))

; See the complete stanza docs at https://dune.readthedocs.io/en/stable/reference/dune-project/index.html
