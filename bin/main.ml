(* callgraph.ml

Usage:
  1) Build your project with typed annotations so .cmt files are produced.
     - With dune: add (flags :standard -bin-annot) if not already on.
     - Or compile a single file: ocamlopt -bin-annot -c foo.ml  (produces foo.cmt)
  2) Build this tool:
       ocamlfind ocamlopt -package compiler-libs.common -linkpkg -o ocaml-callgraph callgraph.ml
  3) Run on one or more .cmt files:
       ./ocaml-callgraph _build/default/src/foo.cmt > graph.dot
  4) Render:
       dot -Tpng graph.dot -o graph.png

Notes:
  • This is a static, best-effort call graph. OCaml has modules, functors, first-class functions, and polymorphism.
    The prototype resolves direct identifier calls where the callee is a named value found as Texp_ident, plus
    simple applications where the function expression reduces to an ident. Indirect calls through higher-order
    values will appear as UNKNOWN.<n> unless you extend resolution.
  • Extend as needed: track env bindings, module paths, functor apps, and external C primitives.
*)

open Cmt_format
open Typedtree
open Printf
module SSet = Set.Make (String)
module SMap = Map.Make (String)

let edges : (string, SSet.t) Hashtbl.t = Hashtbl.create 257
let nodes : (string, unit) Hashtbl.t = Hashtbl.create 257
let add_node name = Hashtbl.replace nodes name ()

let add_edge ~src ~dst =
  add_node src;
  add_node dst;
  let set =
    match Hashtbl.find_opt edges src with Some s -> s | None -> SSet.empty
  in
  Hashtbl.replace edges src (SSet.add dst set)

(* Simple name for a Path.t or fall back *)
let path_name (p : Path.t) : string = Path.name p

(* Name generator for anonymous functions and non-var patterns *)
let gensym =
  let c = ref 0 in
  fun prefix ->
    incr c;
    sprintf "%s$%04d" prefix !c

(* Current function context during traversal *)
let current_fn : string option ref = ref None

(* Helper: record a call if we have a current function *)
let record_call callee =
  match !current_fn with Some src -> add_edge ~src ~dst:callee | None -> ()

(* Extract callee name from an expression when it is a direct ident. *)
let rec callee_of_expr (e : expression) : string option =
  match e.exp_desc with
  | Texp_ident (path, _loc, _valdesc) -> Some (path_name path)
  (* | Texp_constraint (e, _, _, _) -> callee_of_expr e *)
  (* | Texp_coerce (e, _, _) -> callee_of_expr e *)
  | Texp_let (_recflag, _vbs, body) -> callee_of_expr body
  | Texp_new _ | Texp_instvar _ | Texp_setinstvar _ -> None
  | _ -> None

(* Recursive walk over expressions to catch calls and descend. *)
let rec walk_expr (e : expression) : unit =
  match e.exp_desc with
  | Texp_apply (fn, _args) ->
      (* Record a call if function position is a direct ident *)
      (match callee_of_expr fn with
      | Some name -> record_call name
      | None -> record_call (gensym "UNKNOWN"));
      walk_expr fn;
      List.iter (function _, None -> () | _, Some arg -> walk_expr arg) _args
  | Texp_ident (_path, _loc, _valdesc) -> ()
  | Texp_constant _ -> ()
  | Texp_construct (_lid, _desc, args) -> List.iter walk_expr args
  | Texp_tuple es -> List.iter walk_expr es
  | Texp_array es -> List.iter walk_expr es
  | Texp_let (_recflag, vbs, body) ->
      List.iter walk_vb vbs;
      walk_expr body
  | Texp_function (_, f_body) -> (
      match f_body with
      | Tfunction_body e -> walk_expr e
      | Tfunction_cases { cases; _ } ->
          List.iter (fun c -> walk_expr c.c_rhs) cases)
  | Texp_match (e, cases, _value, _partial) ->
      walk_expr e;
      List.iter (fun c -> walk_expr c.c_rhs) cases
  | Texp_try (e, cases, _) ->
      walk_expr e;
      List.iter (fun c -> walk_expr c.c_rhs) cases
  | Texp_sequence (e1, e2) ->
      walk_expr e1;
      walk_expr e2
  | Texp_while (e1, e2) ->
      walk_expr e1;
      walk_expr e2
  | Texp_for (_id, _pat, e1, e2, _dir, e3) ->
      walk_expr e1;
      walk_expr e2;
      walk_expr e3
  | Texp_record { fields; extended_expression; _ } ->
      Array.iter
        (fun (_, fld) ->
          match fld with Kept _ -> () | Overridden (_, e) -> walk_expr e)
        fields;
      Option.iter walk_expr extended_expression
  | Texp_field (e, _lid, _label) -> walk_expr e
  | Texp_setfield (e1, _lid, _label, e2) ->
      walk_expr e1;
      walk_expr e2
  | Texp_ifthenelse (e1, e2, e3_opt) ->
      walk_expr e1;
      walk_expr e2;
      Option.iter walk_expr e3_opt
  | Texp_assert (e, _) | Texp_lazy e -> walk_expr e
  | Texp_object _ -> ()
  | Texp_send (e, _meth) -> walk_expr e
  | Texp_new _ | Texp_instvar _ | Texp_setinstvar _ -> ()
  | Texp_variant (_lbl, e_opt) -> Option.iter walk_expr e_opt
  | Texp_letmodule (_id, _name, _mpre, _mexp, body) -> walk_expr body
  | Texp_letexception (_ext, body) -> walk_expr body
  | Texp_pack _ -> ()
  | Texp_unreachable -> ()
  | Texp_extension_constructor _ -> ()
  | Texp_override (_, _) | Texp_letop _ | Texp_open (_, _) -> ()

and walk_vb (vb : value_binding) : unit =
  let prev = !current_fn in
  let name =
    match vb.vb_pat.pat_desc with
    | Tpat_var (id, _loc, _uid) -> Ident.name id
    | _ -> gensym "anon"
  in
  current_fn := Some name;
  walk_expr vb.vb_expr;
  current_fn := prev

let rec walk_structure (str : structure) : unit =
  List.iter
    (fun item ->
      match item.str_desc with
      | Tstr_value (_recflag, vbs) -> List.iter walk_vb vbs
      | Tstr_module { mb_expr; _ } -> walk_module_expr mb_expr
      | Tstr_recmodule mbs ->
          List.iter (fun { mb_expr; _ } -> walk_module_expr mb_expr) mbs
      | Tstr_include { incl_mod; _ } -> walk_module_expr incl_mod
      | Tstr_primitive _
      | Tstr_type (_, _)
      | Tstr_typext _ | Tstr_exception _ | Tstr_attribute _
      | Tstr_eval (_, _)
      | Tstr_open _ | Tstr_class _ | Tstr_modtype _ | Tstr_class_type _ ->
          ())
    str.str_items

and walk_module_expr (m : module_expr) : unit =
  match m.mod_desc with
  | Tmod_structure s -> walk_structure s
  | Tmod_ident _ -> ()
  | Tmod_functor (_param, body) -> walk_module_expr body
  | Tmod_apply (m1, m2, _coercion) ->
      walk_module_expr m1;
      walk_module_expr m2
  | Tmod_constraint (m, _cty, _coercion, _strength) -> walk_module_expr m
  | Tmod_apply_unit _ | Tmod_unpack (_, _) -> failwith "Not implemented"

let process_cmt_file (path : string) : unit =
  try
    let cmt = Cmt_format.read_cmt path in
    match cmt.cmt_annots with
    | Implementation str -> walk_structure str
    | Interface _sig -> () (* skip .cmti for now or add walk over signatures *)
    | Packed _ -> ()
    | Partial_implementation _ -> ()
    | Partial_interface _ -> ()
  with exn ->
    eprintf "Warning: failed to read %s: %s\n" path (Printexc.to_string exn)

let emit_dot () =
  print_endline "digraph G {";
  print_endline "  rankdir=LR;";
  Hashtbl.iter (fun n _ -> printf "  \"%s\";\n" n) nodes;
  Hashtbl.iter
    (fun src dsts ->
      SSet.iter (fun dst -> printf "  \"%s\" -> \"%s\";\n" src dst) dsts)
    edges;
  print_endline "}"

let () =
  if Array.length Sys.argv < 2 then (
    eprintf "Usage: %s file1.cmt [file2.cmt ...]\n" Sys.argv.(0);
    exit 2);
  for i = 1 to Array.length Sys.argv - 1 do
    process_cmt_file Sys.argv.(i)
  done;
  emit_dot ()
