# Makefile for building call graph examples

# Tool location (relative to examples/ directory)
CG_TOOL := ../_build/default/bin/merlin_callgraph_simple.exe

# OCaml compiler
OCAMLOPT := ocamlopt

# Compiler flags
OCAMLFLAGS := -bin-annot

# Source files
SOURCES := example.ml external_example.ml library_example.ml

# Generated files
CMT_FILES := $(SOURCES:.ml=.cmt)
DOT_FILES := $(SOURCES:.ml=.dot)
PNG_FILES := $(SOURCES:.ml=.png)
SVG_FILES := $(SOURCES:.ml=.svg)

# Functions to analyze (one per file)
EXAMPLE_FUNC := complex_function
EXTERNAL_FUNC := main_caller
LIBRARY_FUNC := mixed_caller

.PHONY: all clean graphs images svg help build

# Default target
all: graphs

# Help message
help:
	@echo "Makefile for OCaml Call Graph Examples"
	@echo ""
	@echo "Targets:"
	@echo "  all, graphs    - Build CMT files and generate DOT graphs"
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
	@echo "  make graphs                           # Generate all graphs with everything"
	@echo "  make graphs FILTER=--no-stdlib        # Generate graphs without stdlib"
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
	@rm -f *.cmi *.cmt *.cmx *.o *.dot *.png *.svg
	@echo "Clean complete!"

# Show what would be generated
info:
	@echo "Source files: $(SOURCES)"
	@echo "CMT files: $(CMT_FILES)"
	@echo "DOT files: $(DOT_FILES)"
	@echo "PNG files: $(PNG_FILES)"
	@echo "SVG files: $(SVG_FILES)"