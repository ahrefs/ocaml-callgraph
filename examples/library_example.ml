(* Example demonstrating different types of function calls *)

(* Local functions defined in this file *)
let local_func1 x = x + 1
let local_func2 y = y * 2

(* Function that calls other local functions *)
let caller_of_locals n =
  let step1 = local_func1 n in
  local_func2 step1

(* Function that calls standard library functions *)
let caller_of_stdlib items =
  let len = List.length items in
  let filtered = List.filter (fun x -> x > 0) items in
  Printf.printf "Filtered %d items\n" len;
  String.concat "," (List.map string_of_int filtered)

(* Mixed function calling both local and stdlib *)  
let mixed_caller data =
  let processed = caller_of_locals data in
  let result = caller_of_stdlib [processed; processed + 1] in
  String.length result + processed

(* If we had external libraries, they would appear as external calls *)
(* For example, if using a library like Base, calls to Base.List.map would be external *)