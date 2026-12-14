import Balas

open Lean

def usage : String :=
  "usage:\n" ++
  "  balas build <Module> --entry <Decl>:<ruby_name>... [-o <file>] [--panic=raise|continue] [--int-max <n>] [--no-comments] [--no-opt]\n" ++
  "  balas doctor <Module> --entry <Decl>...\n" ++
  "  balas test <Module> --trace <Decl> [--seeds 1000] [--steps 200] [--ruby picoruby] [-o <file>]\n" ++
  "  balas dump <Module> <Decl>...\n"

structure Args where
  module : Name := .anonymous
  trace : Option Name := none
  seeds : Nat := 1000
  steps : Nat := 200
  ruby : String := "picoruby"
  entries : Array Balas.Emit.Entry := #[]
  output : Option String := none
  opts : Balas.Emit.Options := {}

def parseEntry (s : String) : Balas.Emit.Entry :=
  match s.splitOn ":" with
  | [d, r] => { decl := d.toName, ruby := r }
  | _ =>
    let n := s.toName
    let r := match n with
      | .str _ last => last
      | _ => "entry"
    { decl := n, ruby := r }

partial def parseArgs (args : List String) (acc : Args) : Except String Args :=
  match args with
  | [] => .ok acc
  | "--entry" :: e :: rest => parseArgs rest { acc with entries := acc.entries.push (parseEntry e) }
  | "-o" :: f :: rest => parseArgs rest { acc with output := some f }
  | "--trace" :: t :: rest => parseArgs rest { acc with trace := some t.toName }
  | "--seeds" :: n :: rest =>
    match n.toNat? with
    | some k => parseArgs rest { acc with seeds := k }
    | none => .error s!"--seeds には自然数を指定する: {n}"
  | "--steps" :: n :: rest =>
    match n.toNat? with
    | some k => parseArgs rest { acc with steps := k }
    | none => .error s!"--steps には自然数を指定する: {n}"
  | "--ruby" :: r :: rest => parseArgs rest { acc with ruby := r }
  | "--panic=continue" :: rest => parseArgs rest { acc with opts := { acc.opts with panicContinue := true } }
  | "--panic=raise" :: rest => parseArgs rest { acc with opts := { acc.opts with panicContinue := false } }
  | "--int-max" :: m :: rest =>
    match m.toNat? with
    | some n => parseArgs rest { acc with opts := { acc.opts with intMax := some n } }
    | none => .error s!"--int-max には自然数を指定する: {m}"
  | "--no-opt" :: rest => parseArgs rest { acc with opts := { acc.opts with optimize := false } }
  | "--no-comments" :: rest => parseArgs rest { acc with opts := { acc.opts with comments := false } }
  | a :: rest =>
    if a.startsWith "-" then .error s!"unknown option {a}"
    else if acc.module.isAnonymous then parseArgs rest { acc with module := a.toName }
    else .error s!"unexpected argument {a}"

def build (args : Args) : IO UInt32 := do
  if args.entries.isEmpty then
    IO.eprintln "error: --entry を 1 つ以上指定する"
    return 2
  let env ← Balas.loadEnv #[args.module]
  match Balas.Emit.generate env args.module args.entries args.opts with
  | .error e =>
    IO.eprintln s!"error: {e}"
    return 1
  | .ok code =>
    match args.output with
    | some f => IO.FS.writeFile f code
    | none => IO.print code
    return 0

def test (args : Args) : IO UInt32 := do
  let some t := args.trace
    | do IO.eprintln "error: --trace <Decl>（UInt32 → Nat → String）を指定する"; return 2
  let env ← Balas.loadEnv #[args.module]
  Balas.Test.run env {
    module := args.module, trace := t, seeds := args.seeds, steps := args.steps,
    ruby := args.ruby, opts := args.opts,
    out := args.output.getD "build/balas_test.rb" }

def doctor (args : Args) : IO UInt32 := do
  let env ← Balas.loadEnv #[args.module]
  let a := Balas.analyze env (args.entries.map (·.decl))
  let externs := a.decls.filter (·.isExtern)
  IO.println s!"到達する宣言: {a.decls.size - externs.size}"
  IO.println s!"使う extern: {externs.size}"
  for d in externs do IO.println s!"  {d.name}"
  for w in a.warnings do IO.println s!"warning: {w}"
  for e in a.errors do IO.println s!"error: {e}"
  return if a.errors.isEmpty then 0 else 1

def dump (mod : String) (decls : List String) : IO UInt32 := do
  let env ← Balas.loadEnv #[mod.toName]
  let mut code : UInt32 := 0
  for d in decls do
    match Balas.findDecl? env d.toName with
    | some decl => IO.println s!"{decl}\n"
    | none =>
      IO.eprintln s!"error: IR not found for {d}"
      code := 1
  return code

def main (args : List String) : IO UInt32 := do
  match args with
  | "dump" :: mod :: decls@(_ :: _) => dump mod decls
  | cmd :: rest =>
    match parseArgs rest {} with
    | .error e =>
      IO.eprintln s!"error: {e}\n{usage}"
      return 2
    | .ok a =>
      if a.module.isAnonymous then
        IO.eprint usage
        return 2
      match cmd with
      | "build" => build a
      | "doctor" => doctor a
      | "test" => test a
      | _ =>
        IO.eprint usage
        return 2
  | [] =>
    IO.eprint usage
    return 2
