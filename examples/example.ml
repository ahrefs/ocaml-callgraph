(* Example OCaml file for testing call graph analysis *)

let helper_function x = x + 1

let another_helper y = y * 2

let rec recursive_func n =
  if n <= 0 then 0
  else recursive_func (n - 1) + helper_function n

let main_function input =
  let processed = helper_function input in
  let doubled = another_helper processed in
  let result = recursive_func doubled in
  result + 10

let simple_caller () =
  main_function 5

(* A function that calls multiple others *)
let complex_function a b =
  let x = helper_function a in
  let y = another_helper b in
  let z = main_function (x + y) in
  simple_caller () + z
