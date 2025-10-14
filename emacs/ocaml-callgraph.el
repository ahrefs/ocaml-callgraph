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
;; Usage:
;;   M-x ocaml-callgraph-generate RET function-name RET cmt-file RET
;;
;; In the call graph buffer:
;;   - Click on a function name to jump to its definition
;;   - RET on a function name to jump to its definition
;;   - q to quit the call graph buffer
;;   - g to regenerate the graph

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
                 (line-end-position))))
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
       ((string-match "^[ \t]*|[ \t]+\\([a-zA-Z0-9_]+\\)[ \t]+|" line)
        (match-string 1 line))
       ;; Pattern 4: Get all known functions on current and surrounding lines
       ;; This handles multi-line ASCII boxes
       (t
        (let ((func-name nil)
              (search-lines (list line)))
          ;; Add previous and next lines for context
          (save-excursion
            (when (zerop (forward-line -1))
              (push (buffer-substring-no-properties
                     (line-beginning-position)
                     (line-end-position))
                    search-lines))
            (goto-char (line-beginning-position))
            (when (zerop (forward-line 2))
              (push (buffer-substring-no-properties
                     (line-beginning-position)
                     (line-end-position))
                    search-lines)))
          ;; Search for known function names in these lines
          (dolist (line search-lines)
            (dolist (loc ocaml-callgraph--locations)
              (when (and (not func-name)
                         (string-match (regexp-quote (car loc)) line))
                (setq func-name (car loc)))))
          (or func-name (thing-at-point 'word t))))))))

;;; Jump to Definition

(defun ocaml-callgraph-jump-to-definition ()
  "Jump to the definition of the function at point."
  (interactive)
  (let* ((func-name (ocaml-callgraph--extract-function-at-point))
         (location (and func-name (cdr (assoc func-name ocaml-callgraph--locations)))))
    (if location
        (let ((file (nth 0 location))
              (line (nth 1 location))
              (col (nth 2 location)))
          (find-file-other-window file)
          (goto-char (point-min))
          (forward-line (1- line))
          (forward-char col)
          (message "Jumped to %s at %s:%d:%d" func-name file line col))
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

(defun ocaml-callgraph--setup-buffer (function-name cmt-file graph-text locations)
  "Setup the call graph buffer with GRAPH-TEXT and LOCATIONS.
FUNCTION-NAME and CMT-FILE are stored for regeneration."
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
            ocaml-callgraph--cmt-file cmt-file)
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
  "Generate and display call graph for FUNCTION-NAME in CMT-FILE."
  (interactive
   (list (read-string "Function name: ")
         (read-file-name "CMT file: " nil nil t nil
                        (lambda (name) (string-suffix-p ".cmt" name)))))
  (message "Generating call graph for %s..." function-name)
  (let* ((result (ocaml-callgraph--generate-graph function-name cmt-file))
         (graph-text (car result))
         (stderr-text (cdr result))
         (locations (ocaml-callgraph--parse-locations stderr-text)))
    (if locations
        (progn
          (pop-to-buffer (ocaml-callgraph--setup-buffer function-name cmt-file
                                                        graph-text locations))
          (message "Call graph generated. %d functions found. Click or press RET on function names to jump."
                   (length locations)))
      (pop-to-buffer (ocaml-callgraph--setup-buffer function-name cmt-file
                                                    graph-text nil))
      (message "Call graph generated (no location information available)"))))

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
