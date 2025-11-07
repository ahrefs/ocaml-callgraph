;;; ocaml-callgraph.el --- Interactive call graph viewer for OCaml -*- lexical-binding: t; -*-

;; Copyright (C) 2025 Koon Wen Lee

;; Author: Koon Wen Lee
;; Version: 0.2.0
;; Package-Requires: ((emacs "25.1") (hierarchy "0.7.0"))
;; Keywords: ocaml, tools, call-graph
;; URL: https://github.com/koonwen/ocaml-callgraph

;;; Commentary:

;; This package provides interactive call graph visualization for OCaml code.
;; It runs the `cg` tool to generate call graphs and displays them in a special
;; buffer where you can click on function names to jump to their definitions.
;;
;; Features:
;;   - Hierarchical tree view with the `hierarchy` package (recommended)
;;   - ASCII art rendering with graph-easy
;;   - Org-mode export for documentation
;;   - Automatic function name inference from cursor position
;;   - Automatic CMT file discovery in _build/default/
;;   - Click-to-jump to function definitions
;;   - Toggle stdlib/external filtering with hotkeys
;;   - Foldable tree nodes (TAB to fold/unfold)
;;
;; Usage:
;;   1. Open an OCaml file and place cursor inside a function
;;   2. M-x ocaml-callgraph-generate-hierarchy RET  (recommended)
;;      or M-x ocaml-callgraph-generate RET  (ASCII art)
;;      or M-x ocaml-callgraph-generate-org RET  (org-mode file)
;;   3. Function name and CMT file are automatically inferred
;;
;; Manual override (with prefix arg):
;;   C-u M-x ocaml-callgraph-generate-hierarchy RET function-name RET cmt-file RET
;;
;; In the hierarchy tree buffer:
;;   - Click or RET on a function name to jump to its definition
;;   - TAB to fold/unfold the current node
;;   - g to regenerate the graph
;;   - s to toggle stdlib filtering
;;   - e to toggle external library filtering
;;   - q to quit the call graph buffer

;;; Code:

(require 'cl-lib)
(require 'hierarchy)
(require 'wid-edit)

;;; Customization

(defgroup ocaml-callgraph nil
  "Interactive call graph viewer for OCaml."
  :group 'tools
  :prefix "ocaml-callgraph-")

(defcustom ocaml-callgraph-executable "cg"
  "Path to the cg executable."
  :type 'string
  :group 'ocaml-callgraph)

(defcustom ocaml-callgraph-default-args '("--format" "grapheasy" "--emit-locations")
  "Default arguments to pass to cg."
  :type '(repeat string)
  :group 'ocaml-callgraph)

(defcustom ocaml-callgraph-filter-stdlib t
  "Whether to filter out stdlib functions by default."
  :type 'boolean
  :group 'ocaml-callgraph)

(defcustom ocaml-callgraph-filter-external nil
  "Whether to filter out external library functions by default."
  :type 'boolean
  :group 'ocaml-callgraph)

(defcustom ocaml-callgraph-use-ascii t
  "Whether to render the graph as ASCII art using graph-easy.
If nil, displays the raw Graph::Easy text format."
  :type 'boolean
  :group 'ocaml-callgraph)

(defcustom ocaml-callgraph-graph-easy-executable "graph-easy"
  "Path to the graph-easy executable."
  :type 'string
  :group 'ocaml-callgraph)

(defcustom ocaml-callgraph-org-directory nil
  "Directory where org-mode call graphs are saved.
If nil, uses the project root or current directory."
  :type '(choice (const :tag "Project root" nil)
                 (directory :tag "Custom directory"))
  :group 'ocaml-callgraph)

;;; Internal Variables

(defvar-local ocaml-callgraph--locations nil
  "Alist of (function-name . (file line col)) for the current call graph.")

(defvar-local ocaml-callgraph--function-name nil
  "The function name used to generate the current call graph.")

(defvar-local ocaml-callgraph--cmt-file nil
  "The CMT file used to generate the current call graph.")

(defvar-local ocaml-callgraph--project-root nil
  "The project root directory for resolving relative file paths.")

;;; Automatic Inference

(defun ocaml-callgraph--infer-function-name ()
  "Infer the function name at point in an OCaml buffer.
Looks for 'let' or 'let rec' declarations."
  (save-excursion
    (let ((original-point (point))
          (found-func nil))
      ;; Search forward from beginning for all top-level functions
      (goto-char (point-min))
      (while (re-search-forward "^let\\s-+\\(rec\\s-+\\)?\\([a-zA-Z_][a-zA-Z0-9_']*\\)" nil t)
        (let ((func-name (match-string 2))
              (func-start (match-beginning 0))
              (func-end (match-end 0)))
          ;; If the cursor is past the start of this function
          (when (>= original-point func-start)
            ;; This could be our function, but check if there's another one after
            (setq found-func func-name))))
      found-func)))

(defun ocaml-callgraph--find-cmt-file (ml-file)
  "Find the corresponding .cmt file for ML-FILE.
Searches in:
1. Same directory as ML-FILE
2. _build/default/ directory (for dune projects)
3. Project subdirectories"
  (when ml-file
    (let* ((base-name (file-name-sans-extension (file-name-nondirectory ml-file)))
           (cmt-name (concat base-name ".cmt"))
           ;; For dune executables: dune__exe__Modulename.cmt
           (exe-cmt-name (concat "dune__exe__" (capitalize base-name) ".cmt"))
           (ml-dir (file-name-directory ml-file))
           (same-dir-cmt (expand-file-name cmt-name ml-dir)))
      (cond
       ;; Check same directory first
       ((file-exists-p same-dir-cmt)
        same-dir-cmt)
       ;; Check _build/default if in a dune project
       (t
        (let ((project-root (locate-dominating-file ml-file "dune-project")))
          (when project-root
            (let ((build-dir (expand-file-name "_build/default" project-root)))
              (when (file-directory-p build-dir)
                ;; Search for library .cmt first, then executable .cmt
                (or (car (directory-files-recursively build-dir
                                                     (concat "^" (regexp-quote cmt-name) "$")
                                                     nil nil t))
                    (car (directory-files-recursively build-dir
                                                     (concat "^" (regexp-quote exe-cmt-name) "$")
                                                     nil nil t))))))))))))

;;; Location Parsing

(defun ocaml-callgraph--parse-locations (stderr-output)
  "Parse location information from STDERR-OUTPUT.
Returns an alist of (function-name . (file line col))."
  (let ((locations nil)
        (in-section nil))
    (dolist (line (split-string stderr-output "\n"))
      (cond
       ((string-match "^=== Function Locations ===$" line)
        (setq in-section t))
       ((string-match "^=== End Locations ===$" line)
        (setq in-section nil))
       ((and in-section (string-match "^\\([^:]+\\):\\([^:]+\\):\\([0-9]+\\):\\([0-9]+\\)$" line))
        (let ((func-name (match-string 1 line))
              (file (match-string 2 line))
              (line-num (string-to-number (match-string 3 line)))
              (col (string-to-number (match-string 4 line))))
          (push (cons func-name (list file line-num col)) locations)))))
    (nreverse locations)))

;;; Function Name Detection

(defun ocaml-callgraph--extract-function-at-point ()
  "Extract the function name at point in the call graph buffer.
Handles Graph::Easy format [ function_name ], ASCII boxes, and plain text."
  (save-excursion
    (let ((line (buffer-substring-no-properties
                 (line-beginning-position)
                 (line-end-position)))
          (col (current-column)))
      ;; Try different patterns to find function name
      (cond
       ;; Pattern 1: Inside brackets [ function_name ]
       ((and (looking-back "\\[[ \t]*\\([a-zA-Z0-9_]+\\)" (line-beginning-position))
             (looking-at "[ \t]*\\]"))
        (match-string 1))
       ;; Pattern 2: Line with [ function_name ]
       ((string-match "\\[[ \t]*\\([a-zA-Z0-9_]+\\)[ \t]*\\]" line)
        (match-string 1 line))
       ;; Pattern 3: Inside ASCII box | function_name |
       ;; Check which function name is at the cursor position
       (t
        (let ((func-name nil)
              (closest-match nil)
              (min-distance most-positive-fixnum))
          ;; Search for all known function names on the current line
          (dolist (loc ocaml-callgraph--locations)
            (let ((name (car loc))
                  (pos 0))
              ;; Find all occurrences of this function name in the line
              (while (string-match (regexp-quote name) line pos)
                (let* ((match-start (match-beginning 0))
                       (match-end (match-end 0))
                       (distance (min (abs (- col match-start))
                                     (abs (- col match-end)))))
                  ;; If cursor is within or very close to this match, use it
                  (when (and (>= col match-start)
                            (<= col match-end))
                    (setq closest-match name
                          min-distance 0))
                  ;; Otherwise track the closest match
                  (when (and (null closest-match)
                            (< distance min-distance))
                    (setq closest-match name
                          min-distance distance)))
                (setq pos (match-end 0)))))
          (or closest-match (thing-at-point 'word t))))))))

;;; Jump to Definition

(defun ocaml-callgraph-jump-to-definition ()
  "Jump to the definition of the function at point."
  (interactive)
  (let* ((func-name (ocaml-callgraph--extract-function-at-point))
         (location (and func-name (cdr (assoc func-name ocaml-callgraph--locations)))))
    (if location
        (let* ((file (nth 0 location))
               (line (nth 1 location))
               (col (nth 2 location))
               ;; Resolve file path relative to project root
               (absolute-file (if (and ocaml-callgraph--project-root
                                      (not (file-name-absolute-p file)))
                                  (expand-file-name file ocaml-callgraph--project-root)
                                file)))
          (find-file-other-window absolute-file)
          (goto-char (point-min))
          (forward-line (1- line))
          (forward-char col)
          (message "Jumped to %s at %s:%d:%d" func-name absolute-file line col))
      (message "No location information for function: %s" (or func-name "unknown")))))

;;; Call Graph Generation

(defun ocaml-callgraph--build-command (function-name cmt-file)
  "Build the command to run cg for FUNCTION-NAME in CMT-FILE."
  (let* ((executable-path (or (executable-find ocaml-callgraph-executable)
                             (error "Cannot find executable '%s'" ocaml-callgraph-executable)))
         (args (copy-sequence ocaml-callgraph-default-args)))
    (when ocaml-callgraph-filter-stdlib
      (setq args (append args '("--no-stdlib"))))
    (when ocaml-callgraph-filter-external
      (setq args (append args '("--no-external"))))
    (append (list executable-path)  ; Use full path
            args
            (list function-name cmt-file))))

(defun ocaml-callgraph--generate-graph (function-name cmt-file)
  "Generate call graph for FUNCTION-NAME in CMT-FILE.
Returns (stdout . stderr) as a cons cell."
  (let ((command (ocaml-callgraph--build-command function-name cmt-file))
        (stderr-file (make-temp-file "ocaml-callgraph-stderr")))
    (unwind-protect
        (with-temp-buffer
          (let* ((exit-code (apply #'call-process
                                  (car command) nil (list t stderr-file) nil (cdr command)))
                 (stdout (buffer-string))
                 (stderr (with-temp-buffer
                          (insert-file-contents stderr-file)
                          (buffer-string))))
            (if (= exit-code 0)
                (cons stdout stderr)
              (error "Failed to generate call graph: %s" (concat stdout stderr)))))
      (when (file-exists-p stderr-file)
        (delete-file stderr-file)))))

;;; ASCII Rendering

(defun ocaml-callgraph--render-ascii (graph-easy-text)
  "Render GRAPH-EASY-TEXT as ASCII art using graph-easy.
Returns the ASCII art string, or nil if graph-easy is not available."
  (when (and ocaml-callgraph-use-ascii
             (executable-find ocaml-callgraph-graph-easy-executable))
    (with-temp-buffer
      (insert graph-easy-text)
      (let ((exit-code (call-process-region
                        (point-min) (point-max)
                        ocaml-callgraph-graph-easy-executable
                        t t nil)))
        (if (= exit-code 0)
            (buffer-string)
          (message "Warning: graph-easy failed, showing text format")
          nil)))))

;;; Buffer Management

(defun ocaml-callgraph--setup-buffer (function-name cmt-file graph-text locations project-root)
  "Setup the call graph buffer with GRAPH-TEXT and LOCATIONS.
FUNCTION-NAME, CMT-FILE, and PROJECT-ROOT are stored for regeneration and jumping."
  (let* ((buffer (get-buffer-create "*OCaml Call Graph*"))
         (ascii-text (ocaml-callgraph--render-ascii graph-text))
         (display-text (or ascii-text graph-text)))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert display-text)
        (goto-char (point-min)))
      (ocaml-callgraph-mode)
      (setq ocaml-callgraph--locations locations
            ocaml-callgraph--function-name function-name
            ocaml-callgraph--cmt-file cmt-file
            ocaml-callgraph--project-root project-root)
      ;; Make function names clickable
      (ocaml-callgraph--make-functions-clickable))
    buffer))

(defun ocaml-callgraph--make-functions-clickable ()
  "Add text properties to make function names clickable in both formats."
  (save-excursion
    (goto-char (point-min))
    ;; Make all occurrences of known function names clickable
    (dolist (loc ocaml-callgraph--locations)
      (let ((func-name (car loc)))
        (goto-char (point-min))
        (while (re-search-forward (regexp-quote func-name) nil t)
          (let ((start (match-beginning 0))
                (end (match-end 0)))
            (add-text-properties
             start end
             (list 'face 'link
                   'mouse-face 'highlight
                   'help-echo (format "Jump to %s (click or RET)" func-name)
                   'ocaml-callgraph-function func-name))))))))

;;; Diagnostic Functions

(defun ocaml-callgraph-diagnose ()
  "Diagnose common issues with ocaml-callgraph setup."
  (interactive)
  (with-output-to-temp-buffer "*OCaml CallGraph Diagnostics*"
    (princ "=== OCaml Call Graph Diagnostics ===\n\n")
    
    ;; Check executable
    (princ (format "Executable path: %s\n" ocaml-callgraph-executable))
    (let ((exe-path (executable-find ocaml-callgraph-executable)))
      (if exe-path
          (progn
            (princ (format "✓ Executable found at: %s\n" exe-path))
            (princ (format "  Permissions: %s\n" (file-modes exe-path))))
        (princ (format "✗ Executable NOT found in PATH\n"))))
    (princ "\n")
    
    ;; Check current buffer
    (princ (format "Current buffer: %s\n" (buffer-name)))
    (princ (format "Buffer file: %s\n" (or (buffer-file-name) "none")))
    (when (buffer-file-name)
      (let* ((project-root-raw (locate-dominating-file (buffer-file-name) "dune-project"))
             (project-root (and project-root-raw (expand-file-name project-root-raw))))
        (if project-root
            (progn
              (princ (format "Project root (from SOURCE file): %s\n" project-root))
              (when (not (string= project-root-raw project-root))
                (princ (format "  (expanded from: %s)\n" project-root-raw)))
              (princ (format "  Writable: %s\n" (if (file-writable-p project-root) "yes" "no")))
              (princ (format "  This is where org files will be saved (not in _build/)\n")))
          (princ (format "Project root (from SOURCE file): not found\n")))))
    (princ "\n")
    
    ;; Check org directory
    (princ (format "Org directory setting: %s\n" (or ocaml-callgraph-org-directory "nil (use project root)")))
    (when ocaml-callgraph-org-directory
      (princ (format "  Exists: %s\n" (if (file-directory-p ocaml-callgraph-org-directory) "yes" "no")))
      (princ (format "  Writable: %s\n" (if (file-writable-p ocaml-callgraph-org-directory) "yes" "no"))))
    (princ "\n")
    
    ;; Check filters
    (princ (format "Filter stdlib: %s\n" ocaml-callgraph-filter-stdlib))
    (princ (format "Filter external: %s\n" ocaml-callgraph-filter-external))
    (princ "\n")
    
    ;; Try to infer function
    (when (and (buffer-file-name) (string-suffix-p ".ml" (buffer-file-name)))
      (let ((func (ocaml-callgraph--infer-function-name)))
        (princ (format "Inferred function: %s\n" (or func "none"))))
      (let ((cmt (ocaml-callgraph--find-cmt-file (buffer-file-name))))
        (princ (format "Found CMT file: %s\n" (or cmt "none")))))
    
    (princ "\n=== Suggestions ===\n")
    (unless (executable-find ocaml-callgraph-executable)
      (princ "- Install the cg tool: dune install\n")
      (princ "- Or set full path: (setq ocaml-callgraph-executable \"/path/to/cg\")\n"))
    (when (and (buffer-file-name) 
               (locate-dominating-file (buffer-file-name) "dune-project")
               (not (file-writable-p (locate-dominating-file (buffer-file-name) "dune-project"))))
      (princ "- Project root is not writable. Set custom directory:\n")
      (princ "  (setq ocaml-callgraph-org-directory \"~/org/callgraphs\")\n"))))

;;; Org-mode Generation

(defun ocaml-callgraph--generate-org (function-name cmt-file)
  "Generate org-mode call graph for FUNCTION-NAME in CMT-FILE.
Returns the org-mode text as a string."
  ;; Get the full executable path
  (let ((executable-path (executable-find ocaml-callgraph-executable)))
    (unless executable-path
      (error "Cannot find executable '%s'. Make sure it's installed and in PATH" 
             ocaml-callgraph-executable))
    
    ;; Build command in correct order: executable, filters, format, args
    ;; IMPORTANT: Use append, not push+nreverse, to maintain correct order
    (let* ((filter-args (append
                         (when ocaml-callgraph-filter-stdlib '("--no-stdlib"))
                         (when ocaml-callgraph-filter-external '("--no-external"))))
           (command (append (list executable-path)
                           filter-args
                           (list "--format" "org" function-name cmt-file)))
           (stderr-file (make-temp-file "ocaml-callgraph-stderr")))
    
    (unwind-protect
        (with-temp-buffer
          (let* ((exit-code (apply #'call-process
                                  (car command) nil (list t stderr-file) nil (cdr command)))
                 (stdout (buffer-string))
                 (stderr (with-temp-buffer
                          (insert-file-contents stderr-file)
                          (buffer-string))))
            (if (= exit-code 0)
                stdout
              (error "Failed to generate org-mode call graph (exit code %d):\nCommand: %s\nStderr: %s\nStdout: %s" 
                     exit-code 
                     (mapconcat 'identity command " ")
                     stderr
                     stdout))))
        (when (file-exists-p stderr-file)
          (delete-file stderr-file))))))

;;;###autoload
(defun ocaml-callgraph-generate-org (function-name cmt-file)
  "Generate and open org-mode call graph for FUNCTION-NAME in CMT-FILE.
When called interactively from an OCaml buffer, automatically infers:
- Function name from cursor position (nearest 'let' declaration)
- CMT file location from _build/default/ directory

With prefix argument, prompts for function name and CMT file."
  (interactive
   (if current-prefix-arg
       ;; With prefix arg: prompt for everything
       (list (read-string "Function name: ")
             (read-file-name "CMT file: " nil nil t nil
                            (lambda (name) (string-suffix-p ".cmt" name))))
     ;; Without prefix arg: try to infer
     (let* ((inferred-func (ocaml-callgraph--infer-function-name))
            (current-file (buffer-file-name))
            (inferred-cmt (and current-file
                              (ocaml-callgraph--find-cmt-file current-file)))
            (func-name (or inferred-func
                          (read-string "Function name (could not infer): ")))
            (cmt-file (or inferred-cmt
                         (read-file-name "CMT file (could not find in _build): " nil nil t nil
                                        (lambda (name) (string-suffix-p ".cmt" name))))))
       (when inferred-func
         (message "Inferred function: %s" inferred-func))
       (when inferred-cmt
         (message "Found CMT file: %s" inferred-cmt))
       (list func-name cmt-file))))
  
  (message "Generating org-mode call graph for %s..." function-name)
  (condition-case err
      (let* ((org-text (ocaml-callgraph--generate-org function-name cmt-file))
             ;; Determine output directory - use SOURCE file location, NOT cmt file!
             ;; CMT files are often in _build which may have restrictive permissions
             (project-root-raw (or ocaml-callgraph-org-directory
                                  (and (buffer-file-name) 
                                       (locate-dominating-file (buffer-file-name) "dune-project"))
                                  ;; Last resort: use current directory
                                  default-directory))
             ;; CRITICAL: Expand ~ and relative paths to absolute paths
             (project-root (expand-file-name project-root-raw))
             ;; Ensure directory exists and is writable
             (output-dir (if (and project-root 
                                 (file-directory-p project-root)
                                 (file-writable-p project-root))
                            project-root
                          ;; Fallback to temp directory if project root isn't writable
                          (progn
                            (message "Warning: %s is not writable, using temporary directory" project-root)
                            temporary-file-directory)))
             ;; Create filename
             (org-filename (expand-file-name 
                           (format "callgraph-%s.org" function-name)
                           output-dir)))
        
        ;; Write org file
        (with-temp-file org-filename
          (insert (format "#+TITLE: Call Graph for %s\n" function-name))
          (insert (format "#+DATE: %s\n" (format-time-string "%Y-%m-%d %H:%M")))
          (insert (format "#+PROPERTY: header-args :eval never\n\n"))
          (insert (format "* Call Graph\n\n"))
          (insert org-text))
        
        ;; Open the org file
        (find-file org-filename)
        (org-mode)
        (goto-char (point-min))
        (message "Org-mode call graph saved to: %s" org-filename))
    (error
     (message "Error generating org-mode call graph: %s" (error-message-string err))
     (error "Failed to generate org-mode call graph: %s" (error-message-string err)))))

;;; Hierarchy Tree Display

(defun ocaml-callgraph--parse-org-to-hierarchy (org-text)
  "Parse ORG-TEXT into a hierarchy structure.
Returns (hierarchy . root-item) where root-item is the starting function."
  (let ((hierarchy (hierarchy-new))
        (root-item nil)
        (parent-map (make-hash-table :test 'equal))  ; Map item -> parent
        (stack '())  ; Stack of (depth . item)
        (lines (split-string org-text "\n" t)))
    
    ;; First pass: build parent relationships
    (dolist (line lines)
      (when (string-match "^\\(\\*+\\) \\(.*\\)$" line)
        (let* ((depth (length (match-string 1 line)))
               (content (match-string 2 line))
               ;; Extract function name and location from org link or plain text
               (item (if (string-match "\\[\\[file:\\([^:]+\\)::\\([0-9]+\\)\\]\\[\\([^]]+\\)\\]\\]" content)
                         (list :name (match-string 3 content)
                               :file (match-string 1 content)
                               :line (string-to-number (match-string 2 content))
                               :cycle nil)
                       ;; Handle cycle markers
                       (if (string-match "\\([^ ]+\\) (cycle)" content)
                           (list :name (match-string 1 content)
                                 :cycle t)
                         (list :name content
                               :cycle nil)))))
          
          ;; Pop stack until we find the parent (depth - 1)
          (while (and stack (>= (caar stack) depth))
            (setq stack (cdr stack)))
          
          ;; Store parent relationship
          (if stack
              (puthash item (cdar stack) parent-map)
            (setq root-item item))
          
          ;; Push current item onto stack
          (push (cons depth item) stack))))
    
    ;; Second pass: build hierarchy using parent map
    (hierarchy-add-tree hierarchy root-item
                       (lambda (item)
                         (let ((parent (gethash item parent-map)))
                           (when parent (list parent)))))
    
    (cons hierarchy root-item)))

(defun ocaml-callgraph--hierarchy-labelfn (item _)
  "Generate label for hierarchy ITEM."
  (let ((name (plist-get item :name))
        (cycle (plist-get item :cycle)))
    (if cycle
        (propertize (format "%s (cycle)" name)
                    'face 'font-lock-comment-face)
      (propertize name
                  'face 'link
                  'mouse-face 'highlight
                  'help-echo "Click or press RET to jump to definition"))))

(defun ocaml-callgraph--hierarchy-jump ()
  "Jump to the definition of the function at point in hierarchy view."
  (interactive)
  (let* ((widget (widget-at (point)))
         (item (when widget (widget-get widget :node)))
         (file (when item (plist-get item :file)))
         (line (when item (plist-get item :line))))
    (if (and file line)
        (progn
          (find-file-other-window file)
          (goto-char (point-min))
          (forward-line (1- line))
          (message "Jumped to %s at %s:%d" (plist-get item :name) file line))
      (message "No location information for function at point"))))

(defun ocaml-callgraph--hierarchy-toggle ()
  "Toggle the hierarchy node at point."
  (interactive)
  (let ((widget (widget-at (point))))
    (when widget
      (widget-apply widget :action))))

(defvar ocaml-callgraph-hierarchy-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "RET") #'ocaml-callgraph--hierarchy-jump)
    (define-key map (kbd "<mouse-1>") #'ocaml-callgraph--hierarchy-jump)
    (define-key map (kbd "q") #'quit-window)
    (define-key map (kbd "g") #'ocaml-callgraph-hierarchy-regenerate)
    (define-key map (kbd "s") #'ocaml-callgraph-toggle-stdlib-filter)
    (define-key map (kbd "e") #'ocaml-callgraph-toggle-external-filter)
    (define-key map (kbd "n") #'next-line)
    (define-key map (kbd "p") #'previous-line)
    (define-key map (kbd "TAB") #'ocaml-callgraph--hierarchy-toggle)
    map)
  "Keymap for `ocaml-callgraph-hierarchy-mode'.")

(define-derived-mode ocaml-callgraph-hierarchy-mode special-mode "OCaml-CallGraph-Tree"
  "Major mode for viewing OCaml call graphs as hierarchical trees.

\\{ocaml-callgraph-hierarchy-mode-map}"
  (setq buffer-read-only t))

(defun ocaml-callgraph-hierarchy-regenerate ()
  "Regenerate the current hierarchy call graph."
  (interactive)
  (unless (and ocaml-callgraph--function-name ocaml-callgraph--cmt-file)
    (user-error "No call graph to regenerate"))
  (ocaml-callgraph-generate-hierarchy ocaml-callgraph--function-name
                                      ocaml-callgraph--cmt-file))

;;;###autoload
(defun ocaml-callgraph-generate-hierarchy (function-name cmt-file)
  "Generate and display hierarchical tree call graph for FUNCTION-NAME in CMT-FILE.
When called interactively from an OCaml buffer, automatically infers:
- Function name from cursor position (nearest 'let' declaration)
- CMT file location from _build/default/ directory

With prefix argument, prompts for function name and CMT file.

This uses the Emacs hierarchy package to display an interactive,
foldable tree view of the call graph."
  (interactive
   (if current-prefix-arg
       ;; With prefix arg: prompt for everything
       (list (read-string "Function name: ")
             (read-file-name "CMT file: " nil nil t nil
                            (lambda (name) (string-suffix-p ".cmt" name))))
     ;; Without prefix arg: try to infer
     (let* ((inferred-func (ocaml-callgraph--infer-function-name))
            (current-file (buffer-file-name))
            (inferred-cmt (and current-file
                              (ocaml-callgraph--find-cmt-file current-file)))
            (func-name (or inferred-func
                          (read-string "Function name (could not infer): ")))
            (cmt-file (or inferred-cmt
                         (read-file-name "CMT file (could not find in _build): " nil nil t nil
                                        (lambda (name) (string-suffix-p ".cmt" name))))))
       (when inferred-func
         (message "Inferred function: %s" inferred-func))
       (when inferred-cmt
         (message "Found CMT file: %s" inferred-cmt))
       (list func-name cmt-file))))
  
  (message "Generating hierarchical call graph for %s..." function-name)
  (condition-case err
      (let* ((org-text (ocaml-callgraph--generate-org function-name cmt-file))
             (parsed (ocaml-callgraph--parse-org-to-hierarchy org-text))
             (hierarchy (car parsed))
             (root-item (cdr parsed))
             (buffer (get-buffer-create (format "*OCaml Call Graph: %s*" function-name))))
        
        (with-current-buffer buffer
          (let ((inhibit-read-only t))
            (erase-buffer)
            
            ;; Store function name and cmt file for regeneration
            (setq ocaml-callgraph--function-name function-name
                  ocaml-callgraph--cmt-file cmt-file)
            
            ;; Insert header
            (insert (propertize (format "Call Graph for: %s\n" function-name)
                               'face 'bold))
            (insert (propertize (format "CMT file: %s\n\n" cmt-file)
                               'face 'font-lock-comment-face))
            (insert (propertize "Keys: RET/click=jump, TAB=fold/unfold, g=refresh, s=toggle stdlib, e=toggle external, q=quit\n\n"
                               'face 'font-lock-doc-face))
            
            ;; Insert the hierarchy tree
            (widget-create 'hierarchy
                          :hierarchy hierarchy
                          :labelfn #'ocaml-callgraph--hierarchy-labelfn)
            
            ;; Setup widgets
            (widget-setup)
            
            ;; Enable the mode after widgets are set up
            (ocaml-callgraph-hierarchy-mode))
          
          (goto-char (point-min))
          (forward-line 4))  ; Move past header
        
        ;; Display the buffer
        (pop-to-buffer buffer)
        (message "Hierarchical call graph generated. Press TAB to fold/unfold, RET to jump."))
    (error
     (message "Error generating hierarchical call graph: %s" (error-message-string err))
     (error "Failed to generate hierarchical call graph: %s" (error-message-string err)))))

;;; Interactive Commands

;;;###autoload
(defun ocaml-callgraph-generate (function-name cmt-file)
  "Generate and display call graph for FUNCTION-NAME in CMT-FILE.
When called interactively from an OCaml buffer, automatically infers:
- Function name from cursor position (nearest 'let' declaration)
- CMT file location from _build/default/ directory

With prefix argument, prompts for function name and CMT file."
  (interactive
   (if current-prefix-arg
       ;; With prefix arg: prompt for everything
       (list (read-string "Function name: ")
             (read-file-name "CMT file: " nil nil t nil
                            (lambda (name) (string-suffix-p ".cmt" name))))
     ;; Without prefix arg: try to infer
     (let* ((inferred-func (ocaml-callgraph--infer-function-name))
            (current-file (buffer-file-name))
            (inferred-cmt (and current-file
                              (ocaml-callgraph--find-cmt-file current-file)))
            (func-name (or inferred-func
                          (read-string "Function name (could not infer): ")))
            (cmt-file (or inferred-cmt
                         (read-file-name "CMT file (could not find in _build): " nil nil t nil
                                        (lambda (name) (string-suffix-p ".cmt" name))))))
       (when inferred-func
         (message "Inferred function: %s" inferred-func))
       (when inferred-cmt
         (message "Found CMT file: %s" inferred-cmt))
       (list func-name cmt-file))))
  (message "Generating call graph for %s..." function-name)
  (let* ((result (ocaml-callgraph--generate-graph function-name cmt-file))
         (graph-text (car result))
         (stderr-text (cdr result))
         (locations (ocaml-callgraph--parse-locations stderr-text))
         ;; Find project root from CMT file or current buffer
         ;; expand-file-name ensures ~ is expanded to absolute path
         (project-root (expand-file-name
                        (or (and cmt-file (locate-dominating-file cmt-file "dune-project"))
                            (and (buffer-file-name) (locate-dominating-file (buffer-file-name) "dune-project"))
                            default-directory))))
    (let* ((buffer (ocaml-callgraph--setup-buffer function-name cmt-file
                                                   graph-text locations project-root))
           ;; Display buffer in another window, like magit does
           (window (display-buffer buffer)))
      ;; Select the window to make it visible and focused
      (when window
        (select-window window))
      (if locations
          (message "Call graph generated. %d functions found. Click or press RET on function names to jump."
                   (length locations))
        (message "Call graph generated (no location information available)")))))

(defun ocaml-callgraph-regenerate ()
  "Regenerate the current call graph."
  (interactive)
  (unless (and ocaml-callgraph--function-name ocaml-callgraph--cmt-file)
    (user-error "No call graph to regenerate"))
  (ocaml-callgraph-generate ocaml-callgraph--function-name
                           ocaml-callgraph--cmt-file))

(defun ocaml-callgraph-toggle-stdlib-filter ()
  "Toggle filtering of stdlib functions and regenerate."
  (interactive)
  (setq ocaml-callgraph-filter-stdlib (not ocaml-callgraph-filter-stdlib))
  (message "Stdlib filtering: %s" (if ocaml-callgraph-filter-stdlib "ON" "OFF"))
  (when (and ocaml-callgraph--function-name ocaml-callgraph--cmt-file)
    (ocaml-callgraph-regenerate)))

(defun ocaml-callgraph-toggle-external-filter ()
  "Toggle filtering of external library functions and regenerate."
  (interactive)
  (setq ocaml-callgraph-filter-external (not ocaml-callgraph-filter-external))
  (message "External library filtering: %s" (if ocaml-callgraph-filter-external "ON" "OFF"))
  (when (and ocaml-callgraph--function-name ocaml-callgraph--cmt-file)
    (ocaml-callgraph-regenerate)))

;;; Major Mode

(defvar ocaml-callgraph-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "RET") #'ocaml-callgraph-jump-to-definition)
    (define-key map (kbd "q") #'quit-window)
    (define-key map (kbd "g") #'ocaml-callgraph-regenerate)
    (define-key map (kbd "s") #'ocaml-callgraph-toggle-stdlib-filter)
    (define-key map (kbd "e") #'ocaml-callgraph-toggle-external-filter)
    map)
  "Keymap for `ocaml-callgraph-mode'.")

(define-derived-mode ocaml-callgraph-mode special-mode "OCaml-CallGraph"
  "Major mode for viewing OCaml call graphs.

\\{ocaml-callgraph-mode-map}"
  (setq buffer-read-only t)
  (setq truncate-lines nil))

;;; Provide

(provide 'ocaml-callgraph)

;;; ocaml-callgraph.el ends here
