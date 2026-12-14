import Balas.Emit.Ruby

/-!
# Balas.Test

`balas test`（FR-09、設計書 11.3）。`UInt32 → Nat → String` 型のトレース関数
（典型は `fun seed n => Balas.trace m seed n`）を、Lean ネイティブ（インタプリタ）と
生成 Ruby の両方で各シードについて実行し、最初に食い違う行を報告する。
-/

open Lean

namespace Balas.Test

unsafe def evalTraceUnsafe (env : Environment) (n : Name) : IO (UInt32 → Nat → String) :=
  IO.ofExcept (env.evalConst (UInt32 → Nat → String) {} n (checkMeta := false))

@[implemented_by evalTraceUnsafe]
opaque evalTrace (env : Environment) (n : Name) : IO (UInt32 → Nat → String)

structure Config where
  module : Name
  trace : Name
  seeds : Nat := 1000
  steps : Nat := 200
  ruby : String := "picoruby"
  out : String := "build/balas_test.rb"
  opts : Emit.Options := {}

def driver (seeds steps : Nat) : String :=
  s!"
seed = 0
while seed < {seeds}
  puts \"#seed \" + brt_nat_repr(seed)
  puts balas_trace(seed, {steps})
  seed += 1
end
"

/-- 空行を除いた行 -/
def lines (s : String) : Array String :=
  ((s.splitOn "\n").filter (· != "")).toArray

def run (env : Environment) (cfg : Config) : IO UInt32 := do
  let f ← evalTrace env cfg.trace
  let mut expected := ""
  for seed in List.range cfg.seeds do
    expected := expected ++ s!"#seed {seed}\n" ++ f (UInt32.ofNat seed) cfg.steps ++ "\n"
  let entry : Emit.Entry := { decl := cfg.trace, ruby := "balas_trace" }
  let code ← match Emit.generate env cfg.module #[entry] cfg.opts with
    | .ok c => pure c
    | .error e =>
      IO.eprintln s!"error: {e}"
      return 1
  -- 生成コードは brt_nat_repr を使っていなくても、ドライバが使うので必ず含める
  let code := if (identsWithPrefix "brt_nat_repr" code).isEmpty then
      code ++ "\n" ++ (Runtime.select ["brt_nat_repr"]).foldl (fun acc f => acc ++ f.text ++ "\n") ""
    else code
  if let some dir := (System.FilePath.mk cfg.out).parent then
    if dir.toString != "" then IO.FS.createDirAll dir
  IO.FS.writeFile cfg.out (code ++ driver cfg.seeds cfg.steps)
  let r ← IO.Process.output { cmd := cfg.ruby, args := #[cfg.out] }
  if r.exitCode != 0 then
    IO.eprintln s!"error: {cfg.ruby} が終了コード {r.exitCode} で終わった\n{r.stderr}"
    return 1
  let exp := lines expected
  let act := lines r.stdout
  let mut seed := ""
  let mut step := 0
  for i in [0:max exp.size act.size] do
    let e := exp[i]?.getD "<なし>"
    let a := act[i]?.getD "<なし>"
    if e.startsWith "#seed " then
      seed := String.ofList (e.toList.drop 6)
      step := 0
    else
      step := step + 1
    if e != a then
      IO.eprintln s!"mismatch: seed {seed}, step {step}"
      IO.eprintln s!"  lean: {e}"
      IO.eprintln s!"  ruby: {a}"
      return 1
  IO.println s!"balas test: {cfg.seeds} seeds × {cfg.steps} steps match ({cfg.ruby})"
  return 0

end Balas.Test
