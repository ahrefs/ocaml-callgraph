(* Example demonstrating external library calls *)
(* Uses the Str library for regular expressions *)

(* Local helper function *)
let is_valid_email email =
  let pattern = Str.regexp "^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}$" in
  Str.string_match pattern email 0

(* Function that processes a string using Str functions *)
let extract_domain email =
  if is_valid_email email then
    let at_index = Str.search_forward (Str.regexp "@") email 0 in
    Some (Str.string_after email (at_index + 1))
  else
    None

(* Function that combines local and external calls *)
let sanitize_email email =
  let trimmed = String.trim email in
  let lowercased = String.lowercase_ascii trimmed in
  match extract_domain lowercased with
  | Some domain ->
      let normalized = Str.global_replace (Str.regexp "\\.+") "." domain in
      Printf.sprintf "valid: %s (domain: %s)" lowercased normalized
  | None ->
      "invalid email"

(* Main function demonstrating the call chain *)
let process_email_list emails =
  List.map sanitize_email emails
  |> List.filter (fun s -> not (Str.string_match (Str.regexp "^invalid") s 0))
  |> String.concat "\n"
