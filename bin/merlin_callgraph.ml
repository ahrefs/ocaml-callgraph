(* Merlin-based call graph analyzer
   
   Usage: ./merlin_callgraph <function_name> <source.ml>
   
   This tool uses merlin-lib to:
   1. Find the definition of a given function
   2. Scan that function for call sites using merlin's analysis
   3. Recursively locate called functions to build a call graph
*)

open Printf
module SSet = Set.Make(String)
module SMap = Map.Make(String)

(* Call graph state *)
let edges : (string, SSet.t) Hashtbl.t = Hashtbl.create 257
let nodes : (string, unit) Hashtbl.t = Hashtbl.create 257
let visited_functions = ref SSet.empty

let add_node name = 
  Hashtbl.replace nodes name ()

let add_edge ~src ~dst =
  add_node src;
  add_node dst;
  let set = match Hashtbl.find_opt edges src with
    | Some s -> s 
    | None -> SSet.empty
  in
  Hashtbl.replace edges src (SSet.add dst set)

(* Configuration for merlin analysis *)
let create_merlin_config filename =
  let config = Merlin_config.initial in
  let config = Merlin_config.add_source_file config filename in
  config

(* Helper to extract function calls from a typed expression using merlin's analysis *)
let extract_calls_from_expr config env typer_result expr =
  let calls = ref [] in
  
  (* Traverse the expression to find function applications *)
  let rec traverse_expr expr =
    match expr.Typedtree.exp_desc with
    | Texp_apply (fn, args) ->
        (* Try to locate the function being called *)
        (match fn.exp_desc with
        | Texp_ident (path, _loc, _valdesc) ->
            let function_name = Path.name path in
            calls := function_name :: !calls;
            (* Also traverse the function expression and arguments *)
            traverse_expr fn;
            List.iter (function 
              | _, None -> () 
              | _, Some arg -> traverse_expr arg) args
        | _ -> 
            (* For complex function expressions, traverse recursively *)
            traverse_expr fn;
            List.iter (function 
              | _, None -> () 
              | _, Some arg -> traverse_expr arg) args)
    
    (* Traverse other expression types recursively *)
    | Texp_let (_, vbs, body) ->
        List.iter (fun vb -> traverse_expr vb.vb_expr) vbs;
        traverse_expr body
    | Texp_function (_, f_body) ->
        (match f_body with
        | Tfunction_body e -> traverse_expr e
        | Tfunction_cases { cases; _ } ->
            List.iter (fun c -> traverse_expr c.c_rhs) cases)
    | Texp_match (e, cases, _, _) ->
        traverse_expr e;
        List.iter (fun c -> traverse_expr c.c_rhs) cases
    | Texp_try (e, cases, _) ->
        traverse_expr e;
        List.iter (fun c -> traverse_expr c.c_rhs) cases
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
          | Kept _ -> () 
          | Overridden (_, e) -> traverse_expr e) fields;
        Option.iter traverse_expr extended_expression
    | Texp_field (e, _, _) -> traverse_expr e
    | Texp_setfield (e1, _, _, e2) -> traverse_expr e1; traverse_expr e2
    | Texp_assert (e, _) | Texp_lazy e -> traverse_expr e
    | Texp_send (e, _) -> traverse_expr e
    | Texp_variant (_, e_opt) -> Option.iter traverse_expr e_opt
    | Texp_letmodule (_, _, _, _, body) -> traverse_expr body
    | Texp_letexception (_, body) -> traverse_expr body
    | _ -> () (* Terminal cases like Texp_ident, Texp_constant, etc. *)
  in
  
  traverse_expr expr;
  !calls

(* Find function definition in a structure *)
let find_function_in_structure function_name structure =
  let rec find_in_items items =
    match items with
    | [] -> None
    | item :: rest ->
        (match item.Typedtree.str_desc with
        | Tstr_value (_, vbs) ->
            let found = List.find_opt (fun vb ->
              match vb.vb_pat.pat_desc with
              | Tpat_var (id, _, _) -> String.equal (Ident.name id) function_name
              | _ -> false) vbs in
            (match found with
            | Some vb -> Some vb.vb_expr
            | None -> find_in_items rest)
        | _ -> find_in_items rest)
  in
  find_in_items structure.str_items

(* Process a source file and build call graph starting from a function *)
let process_file_with_merlin function_name filename =
  try
    (* Create merlin configuration *)
    let config = create_merlin_config filename in
    
    (* Read and parse the file using merlin's pipeline *)
    let source = Merlin_kernel.Msource.text (Merlin_kernel.Msource.get_source filename) in
    let typer_result = Merlin_kernel.Mpipeline.typer_result 
      (Merlin_kernel.Mconfig.initial) source in
      
    let env = typer_result.Merlin_kernel.Mtyper.env in
    let typedtree = typer_result.Merlin_kernel.Mtyper.typedtree in
    
    (* Recursive function to analyze a function and build call graph *)
    let rec analyze_function fname =
      if SSet.mem fname !visited_functions then
        ()
      else begin
        visited_functions := SSet.add fname !visited_functions;
        printf "Analyzing function: %s\n%!" fname;
        
        (* Find the function definition in the typedtree *)
        match typedtree with
        | `Implementation structure ->
            (match find_function_in_structure fname structure with
            | Some expr ->
                let calls = extract_calls_from_expr config env typer_result expr in
                List.iter (fun callee ->
                  add_edge ~src:fname ~dst:callee;
                  printf "  Found call: %s -> %s\n%!" fname callee;
                  (* Recursively analyze called functions *)
                  analyze_function callee) calls
            | None ->
                printf "  Function %s not found in current file\n%!" fname)
        | _ -> 
            printf "  Skipping non-implementation\n%!"
      end
    in
    
    analyze_function function_name
    
  with exn ->
    eprintf "Error processing %s: %s\n" filename (Printexc.to_string exn)

(* Output call graph in DOT format *)
let emit_dot () =
  print_endline "digraph CallGraph {";
  print_endline "  rankdir=LR;";
  print_endline "  node [shape=box];";
  
  (* Output all nodes *)
  Hashtbl.iter (fun n _ -> printf "  \"%s\";\n" n) nodes;
  
  (* Output all edges *)
  Hashtbl.iter (fun src dsts ->
    SSet.iter (fun dst -> printf "  \"%s\" -> \"%s\";\n" src dst) dsts
  ) edges;
  
  print_endline "}"

let usage_msg = "Usage: merlin_callgraph <function_name> <source_file.ml>"

let () =
  if Array.length Sys.argv < 3 then begin
    eprintf "%s\n" usage_msg;
    exit 2
  end;
  
  let function_name = Sys.argv.(1) in
  let filename = Sys.argv.(2) in
  
  if not (Sys.file_exists filename) then begin
    eprintf "Error: File %s does not exist\n" filename;
    exit 1
  end;
  
  printf "Building call graph starting from function '%s' in file '%s'\n%!" function_name filename;
  
  process_file_with_merlin function_name filename;
  emit_dot ()