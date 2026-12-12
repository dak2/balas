import Balas

open Lean

/-- 文字列 `"Foo.bar"` を `Name` にする -/
def parseName (s : String) : Name :=
  s.splitOn "." |>.foldl (fun n c => Name.mkStr n c) Name.anonymous

def usage : String :=
  "usage:\n" ++
  "  balas dump <Module> <Decl>...   宣言の λRC IR を表示する（Q-1 の確認用）\n"

def dump (mod : String) (decls : List String) : IO UInt32 := do
  let env ← Balas.loadEnv #[parseName mod]
  let mut code : UInt32 := 0
  for d in decls do
    match Balas.findDecl? env (parseName d) with
    | some decl => IO.println s!"{decl}\n"
    | none =>
      IO.eprintln s!"error: IR not found for {d}"
      code := 1
  return code

def main (args : List String) : IO UInt32 := do
  match args with
  | "dump" :: mod :: decls@(_ :: _) => dump mod decls
  | _ =>
    IO.eprint usage
    return 2
