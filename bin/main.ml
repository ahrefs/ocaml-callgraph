(* Function-centric call graph analyzer with filtering

   This tool analyzes a single CMT file starting from a specified function,
   recursively following the call chain. Uses compiler-libs for AST traversal.

   Features:
   - Recursive call graph traversal starting from named function
   - Configurable filtering (--no-stdlib, --no-external)
   - Separate debug logs (stderr) and graph output (stdout)
*)

open Printf
module SSet = Set.Make(String)
module SMap = Map.Make(String)

(* Output format type *)
type output_format = DOT | GraphEasy | Org

(* Location information for a function *)
type location_info = {
  file: string;
  line: int;
  col: int;
}

(* Configuration flags *)
let include_stdlib = ref true
let include_external = ref true
let output_format = ref DOT
let emit_locations = ref false

(* Call graph state *)
let edges : (string, SSet.t) Hashtbl.t = Hashtbl.create 257
let nodes : (string, unit) Hashtbl.t = Hashtbl.create 257
let visited_functions = ref SSet.empty
let starting_function = ref ""
let source_file = ref ""  (* The .ml file being analyzed *)

(* Location tracking: function_name -> location_info *)
let locations : (string, location_info) Hashtbl.t = Hashtbl.create 257

(* Helper to check if a function is from stdlib *)
let is_stdlib_function name =
  String.length name > 7 && String.sub name 0 7 = "Stdlib."

(* Get list of installed opam packages dynamically *)
let get_opam_packages () =
  let packages = ref SSet.empty in
  try
    let ic = Unix.open_process_in "opam list --installed --short 2>/dev/null" in
    try
      while true do
        let line = input_line ic in
        let pkg = String.trim line in
        if pkg <> "" then
          packages := SSet.add pkg !packages
      done;
      !packages
    with End_of_file ->
      ignore (Unix.close_process_in ic);
      !packages
  with _ ->
    (* If opam command fails, return empty set *)
    eprintf "Warning: Could not query opam packages. External library detection may be incomplete.\n%!";
    SSet.empty

(* Cache opam packages on first call *)
let opam_packages = lazy (get_opam_packages ())

(* Helper to check if a function is from an external opam library *)
let is_external_library_function name =
  (* Skip stdlib - it's handled separately *)
  if is_stdlib_function name then
    false
  (* Check if the name contains a module path (has a dot) *)
  else if not (String.contains name '.') then
    false (* Simple names without dots are likely local *)
  else
    (* Extract the top-level module name *)
    let top_module =
      try
        let dot_idx = String.index name '.' in
        String.sub name 0 dot_idx
      with Not_found -> name
    in

    (* Convert to lowercase for package name comparison *)
    let pkg_name = String.lowercase_ascii top_module in

    (* Check if this module comes from an installed opam package *)
    SSet.mem pkg_name (Lazy.force opam_packages)

(* Simple add functions that don't check structure (used for basic filtering) *)
let add_node_simple name =
  Hashtbl.replace nodes name ()

let add_edge_simple ~src ~dst =
  add_node_simple src;
  add_node_simple dst;
  let set = match Hashtbl.find_opt edges src with
    | Some s -> s
    | None -> SSet.empty
  in
  Hashtbl.replace edges src (SSet.add dst set)

(* Helper to extract function calls from a typed expression *)
let extract_calls_from_expr expr =
  let calls = ref [] in

  let rec traverse_expr expr =
    match expr.Typedtree.exp_desc with
    | Texp_apply (fn, args) ->
        (* Try to get the function name *)
        (match fn.exp_desc with
        | Texp_ident (path, _loc, _valdesc) ->
            let function_name = Path.name path in
            calls := function_name :: !calls;
            traverse_expr fn;
            List.iter (function
              | _, None -> ()
              | _, Some arg -> traverse_expr arg) args
        | _ ->
            traverse_expr fn;
            List.iter (function
              | _, None -> ()
              | _, Some arg -> traverse_expr arg) args)

    | Texp_let (_, vbs, body) ->
        List.iter (fun vb -> traverse_expr vb.Typedtree.vb_expr) vbs;
        traverse_expr body
    | Texp_function { cases; _ } ->
        List.iter (fun c -> traverse_expr c.Typedtree.c_rhs) cases
    | Texp_match (e, cases, _) ->
        traverse_expr e;
        List.iter (fun c -> traverse_expr c.Typedtree.c_rhs) cases
    | Texp_try (e, cases) ->
        traverse_expr e;
        List.iter (fun c -> traverse_expr c.Typedtree.c_rhs) cases
    | Texp_sequence (e1, e2) ->
        traverse_expr e1; traverse_expr e2
    | Texp_while (e1, e2) ->
        traverse_expr e1; traverse_expr e2
    | Texp_for (_, _, e1, e2, _, e3) ->
        traverse_expr e1; traverse_expr e2; traverse_expr e3
    | Texp_ifthenelse (e1, e2, e3_opt) ->
        traverse_expr e1; traverse_expr e2;
        Option.iter traverse_expr e3_opt
    | Texp_construct (_, _, args) ->
        List.iter traverse_expr args
    | Texp_tuple es | Texp_array es ->
        List.iter traverse_expr es
    | Texp_record { fields; extended_expression; _ } ->
        Array.iter (fun (_, fld) ->
          match fld with
          | Typedtree.Kept _ -> ()
          | Typedtree.Overridden (_, e) -> traverse_expr e) fields;
        Option.iter traverse_expr extended_expression
    | Texp_field (e, _, _) -> traverse_expr e
    | Texp_setfield (e1, _, _, e2) -> traverse_expr e1; traverse_expr e2
    | Texp_assert e | Texp_lazy e -> traverse_expr e
    | Texp_send (e, _) -> traverse_expr e
    | Texp_variant (_, e_opt) -> Option.iter traverse_expr e_opt
    | Texp_letmodule (_, _, _, _, body) -> traverse_expr body
    | Texp_letexception (_, body) -> traverse_expr body
    | _ -> ()
  in

  traverse_expr expr;
  List.rev !calls

(* Find function definition in a structure and capture location *)
let rec find_function_in_structure function_name structure =
  let rec find_in_items items =
    match items with
    | [] -> None
    | item :: rest ->
        (match item.Typedtree.str_desc with
        | Tstr_value (_, vbs) ->
            let found = List.find_opt (fun vb ->
              match vb.Typedtree.vb_pat.pat_desc with
              | Tpat_var (id, _) -> String.equal (Ident.name id) function_name
              | _ -> false) vbs in
            (match found with
            | Some vb ->
                (* Capture location information *)
                let loc = vb.Typedtree.vb_pat.pat_loc in
                let pos = loc.Location.loc_start in
                if !emit_locations && !source_file <> "" then begin
                  let loc_info = {
                    file = !source_file;
                    line = pos.Lexing.pos_lnum;
                    col = pos.Lexing.pos_cnum - pos.Lexing.pos_bol;
                  } in
                  Hashtbl.replace locations function_name loc_info
                end;
                Some vb.Typedtree.vb_expr
            | None -> find_in_items rest)
        | Tstr_module { mb_expr; _ } ->
            (* Also search inside modules *)
            (match mb_expr.Typedtree.mod_desc with
            | Tmod_structure s ->
                (match find_function_in_structure function_name s with
                | Some expr -> Some expr
                | None -> find_in_items rest)
            | _ -> find_in_items rest)
        | _ -> find_in_items rest)
  in
  find_in_items structure.Typedtree.str_items

(* Process a CMT file and build call graph starting from a function *)
let process_cmt_file function_name cmt_file =
  try
    let cmt = Cmt_format.read_cmt cmt_file in

    (* Extract source file name from CMT *)
    (match cmt.cmt_sourcefile with
    | Some sf -> source_file := sf
    | None ->
        (* Fallback: derive from .cmt filename *)
        let base = Filename.chop_extension cmt_file in
        source_file := base ^ ".ml");

    match cmt.cmt_annots with
    | Implementation structure ->
        (* Recursive function to analyze a function and build call graph *)
        let rec analyze_function fname =
          if SSet.mem fname !visited_functions then
            ()
          else begin
            visited_functions := SSet.add fname !visited_functions;
            eprintf "Analyzing function: %s\n%!" fname;

            (* Find the function definition *)
            match find_function_in_structure fname structure with
            | Some expr ->
                let calls = extract_calls_from_expr expr in
                List.iter (fun callee ->
                  let is_stdlib = is_stdlib_function callee in
                  let is_external_lib = is_external_library_function callee in

                  let should_include =
                    (not is_stdlib || !include_stdlib) &&
                    (not is_external_lib || !include_external)
                  in

                  if should_include then begin
                    add_edge_simple ~src:fname ~dst:callee;
                    let call_type =
                      if is_stdlib then " (stdlib)"
                      else if is_external_lib then " (external-lib)"
                      else " (local)"
                    in
                    eprintf "  Found call: %s -> %s%s\n%!" fname callee call_type;
                    (* Recursively analyze called functions *)
                    analyze_function callee
                  end else begin
                    if is_stdlib then
                      eprintf "  Skipping stdlib call: %s -> %s\n%!" fname callee
                    else if is_external_lib then
                      eprintf "  Skipping external library call: %s -> %s\n%!" fname callee
                  end) calls
            | None ->
                eprintf "  Function %s not found in current file\n%!" fname
          end
        in

        analyze_function function_name

    | Interface _ -> eprintf "Skipping interface file\n"
    | Packed _ -> eprintf "Skipping packed file\n"
    | Partial_implementation _ -> eprintf "Skipping partial implementation\n"
    | Partial_interface _ -> eprintf "Skipping partial interface\n"

  with exn ->
    eprintf "Error processing %s: %s\n" cmt_file (Printexc.to_string exn)

(* Output call graph in DOT format *)
let emit_dot () =
  print_endline "digraph CallGraph {";
  print_endline "  rankdir=LR;";
  print_endline "  node [shape=box, style=filled, fillcolor=lightblue];";

  (* Output all nodes *)
  Hashtbl.iter (fun n _ -> printf "  \"%s\";\n" n) nodes;

  (* Output all edges *)
  Hashtbl.iter (fun src dsts ->
    SSet.iter (fun dst -> printf "  \"%s\" -> \"%s\";\n" src dst) dsts
  ) edges;

  print_endline "}"

(* Output call graph in Graph::Easy format *)
let emit_graph_easy () =
  (* Graph::Easy format with flow and rank attributes *)
  (* Set graph to flow south (top to bottom) *)
  print_endline "graph {flow: south;}";
  print_endline "";

  (* Mark the starting function with rank=0 to place it at top *)
  if !starting_function <> "" && Hashtbl.mem nodes !starting_function then begin
    printf "[ %s ] {rank: 0;}\n" !starting_function;
    print_endline ""
  end;

  (* Output all edges *)
  Hashtbl.iter (fun src dsts ->
    SSet.iter (fun dst ->
      printf "[ %s ] -> [ %s ]\n" src dst
    ) dsts
  ) edges

(* Find .cmt file automatically from .ml file *)
let find_cmt_from_ml ml_file =
  let base_name = Filename.basename (Filename.chop_extension ml_file) in
  let ml_dir = Filename.dirname ml_file in
  let cmt_name = base_name ^ ".cmt" in
  (* For dune executables: dune__exe__Modulename.cmt *)
  let exe_cmt_name = "dune__exe__" ^ String.capitalize_ascii base_name ^ ".cmt" in
  
  (* Try to find dune-project first (prefer dune builds) *)
  let rec find_dune_project dir =
    let dune_project = Filename.concat dir "dune-project" in
    if Sys.file_exists dune_project then
      Some dir
    else if dir = "/" || dir = "." then
      None
    else
      find_dune_project (Filename.dirname dir)
  in
  
  match find_dune_project ml_dir with
  | Some project_root ->
      let build_dir = Filename.concat project_root "_build/default" in
      if Sys.file_exists build_dir then begin
        (* Search for .cmt file in _build directory *)
        let rec search_cmt dir =
          try
            let entries = Sys.readdir dir in
            let found = ref None in
            Array.iter (fun entry ->
              if !found = None then
                let path = Filename.concat dir entry in
                if Sys.is_directory path && entry <> "." && entry <> ".." then
                  match search_cmt path with
                  | Some f -> found := Some f
                  | None -> ()
                else if entry = cmt_name || entry = exe_cmt_name then
                  found := Some path
            ) entries;
            !found
          with _ -> None
        in
        match search_cmt build_dir with
        | Some cmt -> Some cmt
        | None ->
            (* Fallback to same directory if not found in _build *)
            let same_dir_cmt = Filename.concat ml_dir cmt_name in
            if Sys.file_exists same_dir_cmt then Some same_dir_cmt else None
      end else begin
        (* No _build directory, try same directory *)
        let same_dir_cmt = Filename.concat ml_dir cmt_name in
        if Sys.file_exists same_dir_cmt then Some same_dir_cmt else None
      end
  | None ->
      (* No dune project, try same directory *)
      let same_dir_cmt = Filename.concat ml_dir cmt_name in
      if Sys.file_exists same_dir_cmt then Some same_dir_cmt else None

(* Output call graph in Org-mode format *)
let emit_org () =
  (* Helper to generate org-mode link for a function *)
  let make_org_link fname =
    match Hashtbl.find_opt locations fname with
    | Some loc ->
        sprintf "[[file:%s::%d][%s]]" loc.file loc.line fname
    | None -> fname
  in

  (* Recursive function to emit org tree with cycle detection *)
  let rec emit_org_tree fname depth path_visited =
    (* Create heading prefix based on depth *)
    let stars = String.make (max 1 depth) '*' in
    let link = make_org_link fname in
    printf "%s %s\n" stars link;

    (* Check if this function has callees *)
    match Hashtbl.find_opt edges fname with
    | Some callees ->
        (* Iterate through callees *)
        SSet.iter (fun callee ->
          (* Check for cycles - if callee is already in current path, don't recurse *)
          if SSet.mem callee path_visited then
            (* Show cycle indicator *)
            printf "%s %s (cycle)\n" (String.make (max 1 (depth + 1)) '*') callee
          else
            (* Recurse into callee *)
            emit_org_tree callee (depth + 1) (SSet.add callee path_visited)
        ) callees
    | None -> ()
  in

  (* Start from the starting function *)
  if !starting_function <> "" && Hashtbl.mem nodes !starting_function then
    emit_org_tree !starting_function 1 (SSet.singleton !starting_function)
  else
    eprintf "Warning: Starting function not found in call graph\n"

(* Emit locations file if requested *)
let emit_locations_file () =
  if !emit_locations then begin
    (* Output to stderr so it doesn't mix with graph output *)
    eprintf "\n=== Function Locations ===\n";
    Hashtbl.iter (fun fname loc ->
      eprintf "%s:%s:%d:%d\n" fname loc.file loc.line loc.col
    ) locations;
    eprintf "=== End Locations ===\n\n"
  end

(* Emit output in the configured format *)
let emit_output () =
  match !output_format with
  | DOT -> emit_dot ()
  | GraphEasy -> emit_graph_easy ()
  | Org -> emit_org ()

let usage_msg = "Usage: cg [OPTIONS] <function_name> <file.cmt|file.ml>"

let () =
  let args = Array.to_list Sys.argv in
  let args = List.tl args in (* Remove program name *)

  let rec parse_args = function
    | "--no-stdlib" :: rest ->
        include_stdlib := false;
        parse_args rest
    | "--no-external" :: rest ->
        include_external := false;
        parse_args rest
    | "--format" :: fmt :: rest ->
        (match String.lowercase_ascii fmt with
        | "dot" -> output_format := DOT
        | "grapheasy" | "graph-easy" -> output_format := GraphEasy
        | "org" -> output_format := Org
        | _ ->
            eprintf "Error: Unknown format '%s'. Valid formats: dot, grapheasy, org\n" fmt;
            exit 2);
        parse_args rest
    | "--emit-locations" :: rest ->
        emit_locations := true;
        parse_args rest
    | "--help" :: _ | "-h" :: _ ->
        printf "%s\n" usage_msg;
        printf "\nOptions:\n";
        printf "  --no-stdlib       Exclude standard library (Stdlib.*) functions from the call graph\n";
        printf "  --no-external     Exclude external opam library functions (dynamically detected from opam switch)\n";
        printf "  --format FORMAT   Output format: 'dot' (default), 'grapheasy', or 'org'\n";
        printf "  --emit-locations  Emit function location information to stderr\n";
        printf "  --help, -h        Show this help message\n";
        printf "\nFormats:\n";
        printf "  dot               Graphviz DOT format (default)\n";
        printf "  grapheasy         Graph::Easy text format\n";
        printf "  org               Org-mode hierarchical tree with jump-to-definition links\n";
        printf "\nInput File:\n";
        printf "  You can provide either a .cmt file directly or a .ml file.\n";
        printf "  When given a .ml file, the tool automatically searches for the\n";
        printf "  corresponding .cmt file in the _build/default/ directory.\n";
        printf "\nLocation Format:\n";
        printf "  function_name:file:line:col\n";
        exit 0
    | function_name :: cmt_file :: [] ->
        (function_name, cmt_file)
    | _ ->
        eprintf "%s\n" usage_msg;
        exit 2
  in

  if List.length args = 0 then begin
    eprintf "%s\n" usage_msg;
    exit 2
  end;

  let function_name, input_file = parse_args args in

  (* Determine if input is .cmt or .ml file and find corresponding .cmt *)
  let cmt_file =
    if Filename.check_suffix input_file ".cmt" then
      input_file
    else if Filename.check_suffix input_file ".ml" then begin
      eprintf "Searching for .cmt file corresponding to %s...\n%!" input_file;
      match find_cmt_from_ml input_file with
      | Some cmt ->
          eprintf "Found .cmt file: %s\n%!" cmt;
          cmt
      | None ->
          eprintf "Error: Could not find .cmt file for %s\n" input_file;
          eprintf "Please ensure the project is built with: dune build\n";
          eprintf "Or provide the .cmt file path directly\n";
          exit 1
    end else begin
      (* Assume it's a .cmt file even without extension *)
      input_file
    end
  in

  if not (Sys.file_exists cmt_file) then begin
    eprintf "Error: File %s does not exist\n" cmt_file;
    eprintf "Make sure to compile your OCaml source with -bin-annot flag to generate .cmt files\n";
    exit 1
  end;

  eprintf "Building call graph starting from function '%s' in file '%s'\n%!" function_name cmt_file;

  (* Store the starting function name for Graph::Easy root annotation *)
  starting_function := function_name;

  (* Automatically enable location emission for org format (needed for links) *)
  if !output_format = Org then
    emit_locations := true;

  process_cmt_file function_name cmt_file;
  emit_locations_file ();
  emit_output ()
