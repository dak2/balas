import Balas.Load
import Balas.Extern

/-!
# Balas.Analyze

エントリから到達する宣言を集め（FR-02）、対応外の構文・型・extern をすべて列挙する（FR-03）。
エラーが 1 件でもあれば変換しない。
-/

open Lean IR

namespace Balas

/-- BRT_INT_MAX（64bit Integer の VM を前提とする。設計書 10.1） -/
def intMax : Nat := 2 ^ 63 - 1

structure Analysis where
  /-- 到達した fdecl と extern（名前順） -/
  decls : Array IR.Decl
  /-- 部分適用の対象（名前順）。配列の添字が関数 ID -/
  papTargets : Array Name
  errors : Array String
  warnings : Array String
  deriving Inhabited

def typeSupported : IRType → Bool
  | .float | .float32 | .struct .. | .union .. => false
  | _ => true

def typeName : IRType → String
  | .float => "float" | .float32 => "float32"
  | .struct .. => "struct" | .union .. => "union"
  | _ => "?"

/-- 本体の中の問題点と、呼び出す宣言名 -/
structure BodyInfo where
  problems : Array String := #[]
  callees : Array Name := #[]
  /-- 部分適用（pap）の対象。クロージャの関数 ID を振る -/
  papTargets : Array Name := #[]

partial def scanBody (b : FnBody) (acc : BodyInfo) (intMax : Nat := Balas.intMax) : BodyInfo :=
  match b with
  | .vdecl x ty e b =>
    let acc := if typeSupported ty then acc
      else { acc with problems := acc.problems.push s!"x_{x.idx} の型 {typeName ty} には対応していない" }
    let acc := scanExpr intMax e acc
    scanBody b acc intMax
  | .jdecl _ xs v b =>
    let acc := xs.foldl (fun acc p => if typeSupported p.ty then acc
      else { acc with problems := acc.problems.push s!"join point の引数の型 {typeName p.ty} には対応していない" }) acc
    scanBody b (scanBody v acc intMax) intMax
  | .case _ _ ty alts =>
    let acc := if typeSupported ty then acc
      else { acc with problems := acc.problems.push s!"case の対象の型 {typeName ty} には対応していない" }
    alts.foldl (fun acc a => scanBody a.body acc intMax) acc
  | .sset _ _ _ _ ty b =>
    let acc := if typeSupported ty then acc
      else { acc with problems := acc.problems.push s!"sset の型 {typeName ty} には対応していない" }
    scanBody b acc intMax
  | .ret _ | .jmp .. | .unreachable => acc
  | b => scanBody b.body acc intMax
where
  scanExpr (intMax : Nat) (e : IR.Expr) (acc : BodyInfo) : BodyInfo :=
    match e with
    | .fap c _ => { acc with callees := acc.callees.push c }
    | .pap c _ => { acc with callees := acc.callees.push c, papTargets := acc.papTargets.push c }
    | .lit (.num n) =>
      if n > intMax then { acc with problems := acc.problems.push s!"数値リテラル {n} が BRT_INT_MAX（{intMax}）を超える" }
      else acc
    | _ => acc

/-- 自己再帰以外の呼び出しで、自分に戻ってくる閉路があるか（FR-12 の警告用、簡易版） -/
partial def selfTailOnly (self : Name) (b : FnBody) : Bool :=
  go b
where
  go : FnBody → Bool
    | .vdecl x _ (.fap c _) b =>
      if c == self then
        match skipRC b with
        | .ret (.var y) => y == x
        | _ => false
      else go b
    | .jdecl _ _ v b => go v && go b
    | .case _ _ _ alts => alts.all (fun a => go a.body)
    | .ret _ | .jmp .. | .unreachable => true
    | b => go b.body
  skipRC : FnBody → FnBody
    | .inc _ _ _ _ b | .dec _ _ _ _ b | .del _ b => skipRC b
    | b => b

def analyze (env : Environment) (entries : Array Name) (intMax : Nat := Balas.intMax) : Analysis := Id.run do
  let mut seen : NameMap (Option Name) := {}   -- 宣言名 → 呼び出し元（経路の復元用）
  let mut todo : Array (Name × Option Name) := entries.map (·, none)
  let mut decls : Array IR.Decl := #[]
  let mut errors : Array String := #[]
  let mut warnings : Array String := #[]
  let mut paps : Array Name := #[]
  let mut fuel := 1000000
  while fuel > 0 do
    fuel := fuel - 1
    match todo.back? with
    | none => break
    | some (n, parent) =>
      todo := todo.pop
      if seen.contains n then continue
      seen := seen.insert n parent
      let path := pathTo seen n
      -- 対応表にある宣言は、IR があっても brt で置き換える（Nat.repr など）
      match findDecl? env n, findExtern? n with
      | none, _ => errors := errors.push s!"{n}: IR が見つからない（経路: {path}）"
      | some d, some _ => decls := decls.push d
      | some (.extern ..), none =>
        errors := errors.push s!"{n}: 対応していない extern（経路: {path}）"
      | some d@(.fdecl _ xs ty body _), none =>
        decls := decls.push d
        for p in xs do
          unless typeSupported p.ty do
            errors := errors.push s!"{n}: 引数 x_{p.x.idx} の型 {typeName p.ty} には対応していない（経路: {path}）"
        unless typeSupported ty do
          errors := errors.push s!"{n}: 戻り値の型 {typeName ty} には対応していない（経路: {path}）"
        let info := scanBody body {} intMax
        for c in info.papTargets do
          unless paps.contains c do paps := paps.push c
        for p in info.problems do
          errors := errors.push s!"{n}: {p}（経路: {path}）"
        for c in info.callees do
          unless seen.contains c do
            todo := todo.push (c, some n)
        if info.callees.contains n && !selfTailOnly n body then
          warnings := warnings.push s!"{n}: 末尾でない自己再帰がある。FemtoRuby（ホスト）では 60 段程度でスタックを超えるので、再帰の深さが入力で決まるなら末尾再帰に書き換える（FR-12）"
  let papTargets := paps.qsort (·.toString < ·.toString)
  return { decls := decls.qsort (·.name.toString < ·.name.toString), papTargets, errors, warnings }
where
  pathTo (seen : NameMap (Option Name)) (n : Name) : String := Id.run do
    let mut path : List String := [n.toString]
    let mut cur := n
    let mut fuel := 1000
    while fuel > 0 do
      fuel := fuel - 1
      match seen.find? cur with
      | some (some p) =>
        path := p.toString :: path
        cur := p
      | _ => break
    return " → ".intercalate path

end Balas
