import Lean

/-!
# Balas.Load

`.olean` に保存された λRC IR（`Lean.IR.Decl`）を取り出す（設計書 第 7 章）。
Lean 本体には手を入れず、`importModules` で環境を作って `Lean.IR.findEnvDecl` で引く。
-/

open Lean

namespace Balas

/-- `mods` を import した環境を作る。`lake exe balas` から呼ぶと `LEAN_PATH` に
利用者のパッケージのビルド結果が入っている。 -/
def loadEnv (mods : Array Name) : IO Environment := do
  initSearchPath (← findSysroot)
  importModules (mods.map fun m => { module := m }) {} (trustLevel := 1024)

/-- 宣言名から IR を引く。import 先（`Init` など）の宣言も取れる。 -/
def findDecl? (env : Environment) (n : Name) : Option IR.Decl :=
  IR.findEnvDecl env n

end Balas
