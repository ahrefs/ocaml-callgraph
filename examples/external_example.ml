(* Example with external function calls *)
open Printf

let local_helper x = x + 1

let another_local y = y * 2

(* This function calls both local and external functions *)
let mixed_function input =
  let processed = local_helper input in
  let doubled = another_local processed in
  (* This calls external printf function *)
  printf "Result: %d\n" doubled;
  doubled

(* Function that calls List module functions (external) *)
let list_processor items =
  let filtered = List.filter (fun x -> x > 0) items in
  let mapped = List.map local_helper filtered in  
  List.fold_left (+) 0 mapped

let main_caller () =
  let result1 = mixed_function 5 in
  let result2 = list_processor [1; 2; -3; 4] in
  result1 + result2