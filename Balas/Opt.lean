import Lean

/-!
# Balas.Opt

IR を Ruby に変換する前の単純化。Balas は `isShared` を常に 1、`reset` を常に 0 として扱うので、
EmitC が通る「その場で更新する」分岐は生成コードでは決して通らない。その死んだ分岐と、
それに伴って不要になる join point・変数を消す。意味は変えない。

1. 定数の伝播と case の畳み込み: `isShared`・数値リテラル・それらのコピーを定数として追い、
   対象が定数の `case` を該当する分岐だけにする。join point の引数も、すべての `jmp` で同じ定数なら伝播する
2. join point の展開: `jmp` が 0 個なら消し、1 個ならその場に展開する（ループにしなくて済む）
3. 不要な変数の削除: 使われない純粋な式（`fap` / `ap` 以外）の `let` を消す
-/

open Lean IR

namespace Balas.Opt

abbrev Consts := List (Nat × Nat)

def argConst (cs : Consts) : Arg → Option Nat
  | .var y => cs.lookup y.idx
  | .erased => some 0

def exprConst (cs : Consts) : IR.Expr → Option Nat
  | .isShared _ => some 1
  | .reset .. => some 0
  | .lit (.num n) => some n
  | .box _ y => cs.lookup y.idx
  | .unbox y => cs.lookup y.idx
  | _ => none

def pickAlt (alts : Array Alt) (v : Nat) : Option FnBody :=
  match alts.find? (fun a => match a with
      | .ctor info _ => info.cidx == v
      | .default _ => false) with
  | some a => some a.body
  | none => (alts.find? (·.isDefault)).map (·.body)

/-- join point ごとの、引数に渡される定数（全 jmp で一致したときだけ some） -/
abbrev JpArgs := List (Nat × Array (Option Nat))

def mergeArgs (old : Option (Array (Option Nat))) (new : Array (Option Nat)) : Array (Option Nat) :=
  match old with
  | none => new
  | some o => (o.zip new).map fun (a, b) => if a == b then a else none

/-- 定数を伝播しながら、各 jmp で渡される引数の定数を集める -/
partial def collectJmps (cs : Consts) (acc : JpArgs) : FnBody → JpArgs
  | .vdecl x _ e b =>
    let cs := match exprConst cs e with
      | some v => (x.idx, v) :: cs
      | none => cs
    collectJmps cs acc b
  | .jdecl _ _ v b => collectJmps cs (collectJmps cs acc v) b
  | .case _ x _ alts =>
    match cs.lookup x.idx >>= pickAlt alts with
    | some body => collectJmps cs acc body
    | none => alts.foldl (fun acc a => collectJmps cs acc a.body) acc
  | .jmp j ys =>
    let vals := ys.map (argConst cs)
    (j.idx, mergeArgs (acc.lookup j.idx) vals) :: acc.filter (·.1 != j.idx)
  | .ret _ | .unreachable => acc
  | b => collectJmps cs acc b.body

/-- 定数の case を畳む。`jps` は join point の引数の定数 -/
partial def fold (jps : JpArgs) (cs : Consts) : FnBody → FnBody
  | .vdecl x ty e b =>
    let cs := match exprConst cs e with
      | some v => (x.idx, v) :: cs
      | none => cs
    .vdecl x ty e (fold jps cs b)
  | .jdecl j xs v b =>
    let csV := match jps.lookup j.idx with
      | some vals => (xs.zip vals).foldl (fun cs (p, v) =>
          match v with
          | some k => (p.x.idx, k) :: cs
          | none => cs) cs
      | none => cs
    .jdecl j xs (fold jps csV v) (fold jps cs b)
  | .case tid x ty alts =>
    match cs.lookup x.idx >>= pickAlt alts with
    | some body => fold jps cs body
    | none => .case tid x ty (alts.map (·.modifyBody (fold jps cs)))
  | b@(.ret _) | b@(.jmp ..) | b@.unreachable => b
  | b => b.setBody (fold jps cs b.body)

partial def countJmps (j : Nat) : FnBody → Nat
  | .jdecl _ _ v b => countJmps j v + countJmps j b
  | .case _ _ _ alts => alts.foldl (fun n a => n + countJmps j a.body) 0
  | .jmp j' _ => if j'.idx == j then 1 else 0
  | .ret _ | .unreachable => 0
  | b => countJmps j b.body

/-- jmp を、引数のコピーと join point の本体で置き換える -/
partial def replaceJmp (j : Nat) (xs : Array Param) (v : FnBody) : FnBody → FnBody
  | .jmp j' ys =>
    if j'.idx == j then
      (xs.zip ys).foldr (fun (p, y) acc =>
        let e : IR.Expr := match y with
          | .var y => .unbox y
          | .erased => .lit (.num 0)
        .vdecl p.x p.ty e acc) v
    else .jmp j' ys
  | .jdecl j' xs' v' b => .jdecl j' xs' (replaceJmp j xs v v') (replaceJmp j xs v b)
  | .case tid x ty alts => .case tid x ty (alts.map (·.modifyBody (replaceJmp j xs v)))
  | b@(.ret _) | b@.unreachable => b
  | b => b.setBody (replaceJmp j xs v b.body)

/-- 使われない join point を消し、1 か所からしか飛ばない join point を展開する -/
partial def inlineJps : FnBody → FnBody
  | .jdecl j xs v b =>
    let v := inlineJps v
    let b := inlineJps b
    match countJmps j.idx b with
    | 0 => b
    | 1 => replaceJmp j.idx xs v b
    | _ => .jdecl j xs v b
  | .case tid x ty alts => .case tid x ty (alts.map (·.modifyBody inlineJps))
  | b@(.ret _) | b@(.jmp ..) | b@.unreachable => b
  | b => b.setBody (inlineJps b.body)

def argUses (x : Nat) : Arg → Bool
  | .var y => y.idx == x
  | .erased => false

def exprUses (x : Nat) : IR.Expr → Bool
  | .ctor _ ys | .fap _ ys | .pap _ ys => ys.any (argUses x)
  | .reuse y _ _ ys | .ap y ys => y.idx == x || ys.any (argUses x)
  | .reset _ y | .proj _ y | .uproj _ y | .sproj _ _ y | .box _ y | .unbox y | .isShared y => y.idx == x
  | .lit _ => false

/-- x を使うか。inc / dec / del は生成コードに現れないので数えない -/
partial def usesVar (x : Nat) : FnBody → Bool
  | .vdecl _ _ e b => exprUses x e || usesVar x b
  | .jdecl _ _ v b => usesVar x v || usesVar x b
  | .set y _ a b => y.idx == x || argUses x a || usesVar x b
  | .setTag y _ b => y.idx == x || usesVar x b
  | .uset y _ z b => y.idx == x || z.idx == x || usesVar x b
  | .sset y _ _ z _ b => y.idx == x || z.idx == x || usesVar x b
  | .inc _ _ _ _ b | .dec _ _ _ _ b | .del _ b => usesVar x b
  | .case _ y _ alts => y.idx == x || alts.any (fun a => usesVar x a.body)
  | .ret a => argUses x a
  | .jmp _ ys => ys.any (argUses x)
  | .unreachable => false

def isPure : IR.Expr → Bool
  | .fap .. | .ap .. => false
  | _ => true

/-- 使われない純粋な let と、inc / dec / del を消す -/
partial def dce : FnBody → FnBody
  | .vdecl x ty e b =>
    let b := dce b
    if isPure e && !usesVar x.idx b then b else .vdecl x ty e b
  | .jdecl j xs v b => .jdecl j xs (dce v) (dce b)
  | .inc _ _ _ _ b | .dec _ _ _ _ b | .del _ b => dce b
  | .case tid x ty alts => .case tid x ty (alts.map (·.modifyBody dce))
  | b@(.ret _) | b@(.jmp ..) | b@.unreachable => b
  | b => b.setBody (dce b.body)

def simplify (b : FnBody) : FnBody := Id.run do
  let mut b := b
  for _ in [0:4] do
    let jps := collectJmps [] [] b
    b := dce (inlineJps (fold jps [] b))
  return b

end Balas.Opt
