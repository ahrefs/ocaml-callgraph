;;; ocaml-callgraph.el --- Interactive call graph viewer for OCaml -*- lexical-binding: t; -*-

;; Copyright (C) 2025 Koon Wen Lee

;; Author: Koon Wen Lee
;; Version: 0.1.0
;; Package-Requires: ((emacs "25.1"))
;; Keywords: ocaml, tools, call-graph
;; URL: https://github.com/koonwen/ocaml-callgraph

;;; Commentary:

;; This package provides interactive call graph visualization for OCaml code.
;; It runs the `cg` tool to generate call graphs and displays them in a special
;; buffer where you can click on function names to jump to their definitions.
;;
;; Features:
;;   - Automatic function name inference from cursor position
;;   - Automatic CMT file discovery in _build/default/
;;   - ASCII art rendering with graph-easy
;;   - Click-to-jump to function definitions
;;   - Toggle stdlib/external filtering with hotkeys
;;
;; Usage:
;;   1. Open an OCaml file and place cursor inside a function
;;   2. M-x ocaml-callgraph-generate RET
;;   3. Function name and CMT file are automatically inferred
;;
;; Manual override (with prefix arg):
;;   C-u M-x ocaml-callgraph-generate RET function-name RET cmt-file RET
;;
;; In the call graph buffer:
;;   - Click on a function name to jump to its definition
;;   - RET on a function name to jump to its definition
;;   - g to regenerate the graph
;;   - s to toggle stdlib filtering
;;   - e to toggle external library filtering
;;   - q to quit the call graph buffer

;;; Code:

(require 'cl-lib)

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
  (let ((args (copy-sequence ocaml-callgraph-default-args)))
    (when ocaml-callgraph-filter-stdlib
      (setq args (append args '("--no-stdlib"))))
    (when ocaml-callgraph-filter-external
      (setq args (append args '("--no-external"))))
    (append (list ocaml-callgraph-executable)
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
