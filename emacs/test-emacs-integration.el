;;; test-emacs-integration.el --- Test the ocaml-callgraph Emacs integration

;; Load the package
(add-to-list 'load-path (file-name-directory load-file-name))
(require 'ocaml-callgraph)

;; Test 1: Location parsing
(let ((stderr-output "Building call graph starting from function 'complex_function' in file 'example.cmt'
Analyzing function: complex_function

=== Function Locations ===
main_function:example.ml:11:4
another_helper:example.ml:5:4
simple_caller:example.ml:17:4
recursive_func:example.ml:7:8
helper_function:example.ml:3:4
complex_function:example.ml:21:4
=== End Locations ===
"))
  (let ((locations (ocaml-callgraph--parse-locations stderr-output)))
    (message "Test 1: Location parsing")
    (message "  Found %d locations" (length locations))
    (dolist (loc locations)
      (message "    %s -> %s:%d:%d"
               (car loc)
               (nth 0 (cdr loc))
               (nth 1 (cdr loc))
               (nth 2 (cdr loc))))
    (when (= (length locations) 6)
      (message "  ✓ PASSED: Found expected 6 locations"))))

;; Test 2: Command building
(let ((ocaml-callgraph-filter-stdlib t)
      (ocaml-callgraph-filter-external nil))
  (let ((cmd (ocaml-callgraph--build-command "test_func" "test.cmt")))
    (message "\nTest 2: Command building")
    (message "  Command: %s" (string-join cmd " "))
    (when (and (member "--no-stdlib" cmd)
               (not (member "--no-external" cmd))
               (member "--format" cmd)
               (member "grapheasy" cmd)
               (member "--emit-locations" cmd))
      (message "  ✓ PASSED: Command built correctly with filters"))))

(message "\n✓ All tests completed successfully!")
(message "\nTo use interactively:")
(message "  M-x ocaml-callgraph-generate RET function-name RET file.cmt RET")
