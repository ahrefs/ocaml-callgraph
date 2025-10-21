# Makefile for building call graph examples

# Tool location (relative to examples/ directory)
CG_TOOL := ../_build/default/bin/main.exe

# OCaml compiler
OCAMLOPT := ocamlopt

# Compiler flags
OCAMLFLAGS := -bin-annot

# Source files
SOURCES := example.ml external_example.ml library_example.ml

# Generated files
CMT_FILES := $(SOURCES:.ml=.cmt)
DOT_FILES := $(SOURCES:.ml=.dot)
GRAPHEASY_FILES := $(SOURCES:.ml=.txt)
ASCII_FILES := $(SOURCES:.ml=.ascii)
PNG_FILES := $(SOURCES:.ml=.png)
SVG_FILES := $(SOURCES:.ml=.svg)

# Functions to analyze (one per file)
EXAMPLE_FUNC := complex_function
EXTERNAL_FUNC := sanitize_email
LIBRARY_FUNC := mixed_caller

.PHONY: all clean graphs grapheasy ascii images svg help build

# Default target
all: graphs

# Help message
help:
	@echo "Makefile for OCaml Call Graph Examples"
	@echo ""
	@echo "Targets:"
	@echo "  all, graphs    - Build CMT files and generate DOT graphs"
	@echo "  grapheasy      - Generate Graph::Easy text format files"
	@echo "  ascii          - Generate ASCII art from Graph::Easy files (requires graph-easy)"
	@echo "  images         - Generate PNG images from DOT files (requires graphviz)"
	@echo "  svg            - Generate SVG images from DOT files (requires graphviz)"
	@echo "  clean          - Remove all generated files"
	@echo "  help           - Show this help message"
	@echo ""
	@echo "Options:"
	@echo "  FILTER=--no-stdlib          - Exclude standard library functions"
	@echo "  FILTER=--no-external        - Exclude external opam libraries"
	@echo "  FILTER=--no-stdlib --no-external - Only local functions"
	@echo ""
	@echo "Examples:"
	@echo "  make graphs                           # Generate DOT graphs"
	@echo "  make grapheasy FILTER=--no-stdlib     # Generate Graph::Easy format without stdlib"
	@echo "  make ascii FILTER='--no-stdlib --no-external'  # ASCII art with only local functions"
	@echo "  make images FILTER='--no-stdlib --no-external'  # PNG with only local functions"

# Build CMT files from source
%.cmt: %.ml
	@echo "Compiling $< to generate CMT file..."
	@$(OCAMLOPT) $(OCAMLFLAGS) -c $<

# Generate DOT file for example.ml
example.dot: example.cmt
	@echo "Generating call graph for $(EXAMPLE_FUNC) in example.ml..."
	@$(CG_TOOL) $(FILTER) $(EXAMPLE_FUNC) $< > $@ 2>/dev/null

# Generate DOT file for external_example.ml
external_example.dot: external_example.cmt
	@echo "Generating call graph for $(EXTERNAL_FUNC) in external_example.ml..."
	@$(CG_TOOL) $(FILTER) $(EXTERNAL_FUNC) $< > $@ 2>/dev/null

# Generate DOT file for library_example.ml
library_example.dot: library_example.cmt
	@echo "Generating call graph for $(LIBRARY_FUNC) in library_example.ml..."
	@$(CG_TOOL) $(FILTER) $(LIBRARY_FUNC) $< > $@ 2>/dev/null

# Generate all DOT graphs
graphs: $(CMT_FILES) $(DOT_FILES)
	@echo "All DOT graphs generated successfully!"

# Generate Graph::Easy file for example.ml
example.txt: example.cmt
	@echo "Generating Graph::Easy format for $(EXAMPLE_FUNC) in example.ml..."
	@$(CG_TOOL) --format grapheasy $(FILTER) $(EXAMPLE_FUNC) $< > $@ 2>/dev/null

# Generate Graph::Easy file for external_example.ml
external_example.txt: external_example.cmt
	@echo "Generating Graph::Easy format for $(EXTERNAL_FUNC) in external_example.ml..."
	@$(CG_TOOL) --format grapheasy $(FILTER) $(EXTERNAL_FUNC) $< > $@ 2>/dev/null

# Generate Graph::Easy file for library_example.ml
library_example.txt: library_example.cmt
	@echo "Generating Graph::Easy format for $(LIBRARY_FUNC) in library_example.ml..."
	@$(CG_TOOL) --format grapheasy $(FILTER) $(LIBRARY_FUNC) $< > $@ 2>/dev/null

# Generate all Graph::Easy files
grapheasy: $(CMT_FILES) $(GRAPHEASY_FILES)
	@echo "All Graph::Easy files generated successfully!"

# Generate ASCII art from Graph::Easy file using graph-easy tool
%.ascii: %.txt
	@echo "Generating ASCII art for $<..."
	@if command -v graph-easy >/dev/null 2>&1; then \
		graph-easy $< > $@; \
	else \
		echo "Error: graph-easy tool not found. Install with: cpan Graph::Easy" >&2; \
		echo "Falling back to plain text format..." >&2; \
		cp $< $@; \
	fi

# Generate all ASCII art files
ascii: grapheasy $(ASCII_FILES)
	@echo "All ASCII art files generated successfully!"
	@if ! command -v graph-easy >/dev/null 2>&1; then \
		echo "Note: graph-easy tool not installed. Files contain Graph::Easy text format." >&2; \
		echo "Install with: cpan Graph::Easy" >&2; \
	fi

# Generate PNG from DOT
%.png: %.dot
	@echo "Generating PNG for $<..."
	@dot -Tpng $< -o $@

# Generate SVG from DOT
%.svg: %.dot
	@echo "Generating SVG for $<..."
	@dot -Tsvg $< -o $@

# Generate all PNG images
images: graphs $(PNG_FILES)
	@echo "All PNG images generated successfully!"

# Generate all SVG images
svg: graphs $(SVG_FILES)
	@echo "All SVG images generated successfully!"

# Clean generated files
clean:
	@echo "Cleaning generated files..."
	@rm -f *.cmi *.cmt *.cmx *.o *.dot *.txt *.ascii *.png *.svg
	@echo "Clean complete!"

# Show what would be generated
info:
	@echo "Source files: $(SOURCES)"
	@echo "CMT files: $(CMT_FILES)"
	@echo "DOT files: $(DOT_FILES)"
	@echo "Graph::Easy files: $(GRAPHEASY_FILES)"
	@echo "ASCII art files: $(ASCII_FILES)"
	@echo "PNG files: $(PNG_FILES)"
	@echo "SVG files: $(SVG_FILES)"