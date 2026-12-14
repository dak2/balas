import Balas.Analyze
import Balas.Runtime
import Balas.Util
import Balas.Opt

/-!
# Balas.Emit.Ruby

λRC IR → Ruby（設計書 第 9 章）。Lean の 1 宣言を Ruby のトップレベルメソッド 1 つにする。

- join point か自己末尾呼び出しを含む宣言だけを `while` ループにする。
  `jmp` と自己末尾呼び出しは IR で常に末尾位置にあるので、引数を代入して `__jp` を
  切り替えたあとは何もせずにループの先頭に戻る（`next` を使わない）。
- inc / dec / del は無視する（mruby/c の参照カウントに任せる）。
- `isShared` は常に 1、`reset` は常に 0（再利用不可）、`reuse` は常に新しく作る。
-/

open Lean IR

namespace Balas.Emit

structure Entry where
  decl : Name
  ruby : String
  deriving Inhabited

structure Options where
  panicContinue : Bool := false
  comments : Bool := true
  /-- BRT_INT_MAX の上書き（--int-max）。none なら 2^63 - 1 -/
  intMax : Option Nat := none
  /-- Balas.Opt による単純化（--no-opt で切る） -/
  optimize : Bool := true
  deriving Inhabited

def var (x : VarId) : String := s!"x_{x.idx}"

def arg : Arg → String
  | .var x => var x
  | .erased => "0"

def methodName (n : Name) : String := n.mangle "l_"
def constName (n : Name) : String := "$c_" ++ n.mangle ""

structure Ctx where
  decls : NameMap IR.Decl
  self : Name
  params : Array Param
  /-- join point の番号 → 仮引数 -/
  jps : List (Nat × Array Param)
  useJp : Bool
  /-- 部分適用の対象 → 関数 ID -/
  fids : NameMap Nat

abbrev M := ReaderT Ctx (StateT (Array String) (Except String))

def line (ind : Nat) (s : String) : M Unit :=
  modify (·.push (indentStr ind ++ s))

def isConst (decls : NameMap IR.Decl) (n : Name) : Bool :=
  match decls.find? n with
  | some (.fdecl _ xs ..) => xs.isEmpty
  | _ => false

def ctorStr (i : CtorInfo) (ys : Array Arg) : String :=
  if i.isScalar && ys.isEmpty then toString i.cidx
  else
    let n := i.size + i.usize + i.ssize
    let fields := (List.range n).map fun k => (ys[k]?.map arg).getD "0"
    "[" ++ ", ".intercalate (toString i.cidx :: fields) ++ "]"

def callStr (c : Name) (ys : Array Arg) : M String := do
  let ctx ← read
  match ctx.decls.find? c, findExtern? c with
  | some d, some impl =>
    let args := (ys.zip d.params).filterMap fun (y, p) => if p.ty.isErased then none else some (arg y)
    return impl.apply args
  | some (.extern ..), none => throw s!"対応していない extern {c}"
  | some (.fdecl _ xs ..), none =>
    if xs.isEmpty then return constName c
    return s!"{methodName c}({", ".intercalate (ys.map arg).toList})"
  | none, _ => throw s!"IR が見つからない: {c}"

def exprStr : IR.Expr → M String
  | .ctor i ys => return ctorStr i ys
  | .reset .. => return "0"
  | .reuse _ i _ ys => return ctorStr i ys
  | .proj i x => return s!"{var x}[{1 + i}]"
  | .uproj i x => return s!"{var x}[{1 + i}]"
  | .sproj n off x => return s!"{var x}[{1 + n + off}]"
  | .fap c ys => callStr c ys
  | .pap c ys => do
    let ctx ← read
    let some fid := ctx.fids.find? c | throw s!"関数 ID が振られていない: {c}"
    let some d := ctx.decls.find? c | throw s!"IR が見つからない: {c}"
    let args := ", ".intercalate (ys.map arg).toList
    return s!"[:pap, {fid}, {d.params.size}, [{args}]]"
  | .ap x ys => return s!"brt_apply({var x}, [{", ".intercalate (ys.map arg).toList}])"
  | .box _ x => return var x
  | .unbox x => return var x
  | .lit (.num n) => return toString n
  | .lit (.str s) => return rubyStr s
  | .isShared _ => return "1"

partial def skipRC : FnBody → FnBody
  | .inc _ _ _ _ b | .dec _ _ _ _ b | .del _ b => skipRC b
  | b => b

/-- 仮引数 `ps` に実引数 `ys` を同時に代入する（引数どうしの上書きを防ぐため一時変数を経由） -/
def assignParams (ind : Nat) (ps : Array Param) (ys : Array Arg) : M Unit := do
  let pairs := (ps.zip ys).filter fun (p, y) => arg y != var p.x
  if pairs.size == 1 then
    for (p, y) in pairs do line ind s!"{var p.x} = {arg y}"
  else
    let mut i := 0
    for (_, y) in pairs do
      line ind s!"__t{i} = {arg y}"
      i := i + 1
    i := 0
    for (p, _) in pairs do
      line ind s!"{var p.x} = __t{i}"
      i := i + 1

partial def emitBody (ind : Nat) (b : FnBody) : M Unit := do
  let ctx ← read
  match b with
  | .vdecl x _ e@(.fap c ys) b =>
    let isTail := c == ctx.self && (match skipRC b with
      | .ret (.var y) => y == x
      | _ => false)
    if isTail then
      line ind "# 自己末尾呼び出し → ループ"
      assignParams ind ctx.params ys
      if ctx.useJp then line ind "__jp = 0"
    else
      line ind s!"{var x} = {← exprStr e}"
      emitBody ind b
  | .vdecl x _ e b =>
    line ind s!"{var x} = {← exprStr e}"
    emitBody ind b
  | .jdecl _ _ _ b => emitBody ind b
  | .set x i y b =>
    line ind s!"{var x}[{1 + i}] = {arg y}"
    emitBody ind b
  | .setTag x cidx b =>
    line ind s!"{var x}[0] = {cidx}"
    emitBody ind b
  | .uset x i y b =>
    line ind s!"{var x}[{1 + i}] = {var y}"
    emitBody ind b
  | .sset x i off y _ b =>
    line ind s!"{var x}[{1 + i + off}] = {var y}"
    emitBody ind b
  | .inc _ _ _ _ b | .dec _ _ _ _ b | .del _ b => emitBody ind b
  | .case _ x ty alts =>
    let scrut := if ty.isScalar then var x else s!"brt_tag({var x})"
    line ind s!"case {scrut}"
    for alt in alts do
      match alt with
      | .ctor info body =>
        line ind s!"when {info.cidx}"
        emitBody (ind + 1) body
      | .default body =>
        line ind "else"
        emitBody (ind + 1) body
    line ind "end"
  | .ret y => line ind s!"return {arg y}"
  | .jmp j ys =>
    match ctx.jps.lookup j.idx with
    | none => throw s!"join point block_{j.idx} が見つからない"
    | some ps =>
      assignParams ind ps ys
      line ind s!"__jp = {j.idx}"
  | .unreachable => line ind "return brt_unreachable"

/-- join point を出現順（前順）に集める -/
partial def collectJps (b : FnBody) (acc : Array (JoinPointId × Array Param × FnBody)) :
    Array (JoinPointId × Array Param × FnBody) :=
  match b with
  | .jdecl j xs v b => collectJps b (collectJps v (acc.push (j, xs, v)))
  | .case _ _ _ alts => alts.foldl (fun acc a => collectJps a.body acc) acc
  | .ret _ | .jmp .. | .unreachable => acc
  | b => collectJps b.body acc

partial def hasSelfTail (self : Name) : FnBody → Bool
  | .vdecl x _ (.fap c _) b =>
    (c == self && (match skipRC b with
      | .ret (.var y) => y == x
      | _ => false)) || hasSelfTail self b
  | .jdecl _ _ v b => hasSelfTail self v || hasSelfTail self b
  | .case _ _ _ alts => alts.any (fun a => hasSelfTail self a.body)
  | .ret _ | .jmp .. | .unreachable => false
  | b => hasSelfTail self b.body

def emitDecl (decls : NameMap IR.Decl) (fids : NameMap Nat) (opts : Options) (d : IR.Decl) :
    Except String (Array String) := do
  match d with
  | .extern .. => return #[]
  | .fdecl f xs _ body _ =>
    if (findExtern? f).isSome then return #[]
    let body := if opts.optimize then Opt.simplify body else body
    let jps := collectJps body #[]
    let tail := hasSelfTail f body
    let ctx : Ctx := {
      decls, self := f, params := xs,
      jps := jps.toList.map fun (j, ps, _) => (j.idx, ps),
      useJp := !jps.isEmpty, fids }
    let m : M Unit := do
      if opts.comments then line 0 s!"# {f}"
      line 0 s!"def {methodName f}({", ".intercalate (xs.map (var ·.x)).toList})"
      if jps.isEmpty && !tail then
        emitBody 1 body
      else if jps.isEmpty then
        line 1 "while true"
        emitBody 2 body
        line 1 "end"
      else
        -- join point の引数は、Ruby がローカル変数と認識するよう先に宣言しておく
        for (_, ps, _) in jps do
          for p in ps do line 1 s!"{var p.x} = 0"
        line 1 "__jp = 0"
        line 1 "while true"
        line 2 "case __jp"
        line 2 "when 0"
        emitBody 3 body
        for (j, _, v) in jps do
          line 2 s!"when {j.idx}"
          emitBody 3 v
        line 2 "end"
        line 1 "end"
      line 0 "end"
    let ((), lines) ← (m.run ctx).run #[]
    return lines

/-- 定数（引数 0 の宣言）が依存する定数。関数を経由した依存もたどる -/
partial def constDeps (decls : NameMap IR.Decl) (c : Name) : Array Name := Id.run do
  let mut seen : NameSet := {}
  let mut out : Array Name := #[]
  let mut todo : List Name := callees c
  let mut fuel := 100000
  while fuel > 0 do
    fuel := fuel - 1
    match todo with
    | [] => break
    | n :: rest =>
      todo := rest
      if seen.contains n then continue
      seen := seen.insert n
      if isConst decls n then out := out.push n
      else todo := callees n ++ todo
  return out
where
  callees (n : Name) : List Name :=
    match decls.find? n with
    | some (.fdecl _ _ _ body _) => (scanBody body {} Balas.intMax).callees.toList
    | _ => []

/-- 定数を依存順に並べる -/
def constOrder (decls : NameMap IR.Decl) (consts : Array Name) : Array Name := Id.run do
  let mut done : NameSet := {}
  let mut out : Array Name := #[]
  -- 深さ優先で、依存先を先に出す
  let mut stack : List (Name × Bool) := consts.toList.reverse.map (·, false)
  let mut fuel := 1000000
  while fuel > 0 do
    fuel := fuel - 1
    match stack with
    | [] => break
    | (n, expanded) :: rest =>
      stack := rest
      if done.contains n then continue
      if expanded then
        done := done.insert n
        out := out.push n
      else
        stack := (n, true) :: rest
        for d in constDeps decls n do
          unless done.contains d do stack := (d, false) :: stack
  return out

/-- クロージャのディスパッチャ（設計書 9.4）。pap で参照された宣言だけを対象にする -/
def dispatcher (decls : NameMap IR.Decl) (targets : Array Name) : Except String (Array String) := do
  let mut out : Array String := #["def __call(fid, args)"]
  unless targets.isEmpty do
    out := out.push "  case fid"
    let mut fid := 0
    for c in targets do
      let some d := decls.find? c | throw s!"IR が見つからない: {c}"
      let xs := d.params
      let call ← match findExtern? c, d with
        | some impl, _ =>
          let args := (List.range xs.size).filterMap fun k =>
            if (xs[k]?.map (·.ty.isErased)).getD false then none else some s!"args[{k}]"
          pure (impl.apply args.toArray)
        | none, .extern .. => throw s!"対応していない extern {c}"
        | none, .fdecl .. =>
          let args := (List.range xs.size).map fun k => s!"args[{k}]"
          pure s!"{methodName c}({", ".intercalate args})"
      out := out ++ #[s!"  when {fid}  # {c}", s!"    return {call}"]
      fid := fid + 1
    out := out.push "  end"
  out := out ++ #["  raise \"balas: unknown closure id\"", "end"]
  return out

/-- エントリの型に現れる列挙型（フィールドのないコンストラクタだけの帰納型） -/
def enumsOf (env : Environment) (n : Name) : Array Name := Id.run do
  let some ci := env.find? n | return #[]
  let mut out : Array Name := #[]
  for c in ci.type.getUsedConstants do
    if [``Bool, ``Unit, ``PUnit, ``Decidable].contains c then continue
    if let some (.inductInfo v) := env.find? c then
      if v.numIndices == 0 && !v.ctors.isEmpty && v.ctors.all (fun k =>
          match env.find? k with
          | some (.ctorInfo cv) => cv.numFields == 0
          | _ => false) then
        out := out.push c
  return out

/-- `Traffic.Light` → `TRAFFIC_LIGHT`（末尾 2 成分） -/
def enumPrefix (n : Name) : String :=
  let comps := n.components.filterMap fun
    | .str _ s => some s
    | _ => none
  let last2 := comps.drop (comps.length - 2)
  "_".intercalate (last2.map upperSnake)

def enumConsts (env : Environment) (entries : Array Entry) : Array String := Id.run do
  let mut seen : NameSet := {}
  let mut out : Array String := #[]
  for e in entries do
    for t in enumsOf env e.decl do
      if seen.contains t then continue
      seen := seen.insert t
      let some (.inductInfo v) := env.find? t | continue
      out := out.push s!"# {t}"
      for k in v.ctors do
        if let some (.ctorInfo cv) := env.find? k then
          let cname := match k with
            | .str _ s => upperSnake s
            | _ => toString cv.cidx
          out := out.push s!"{enumPrefix t}_{cname} = {cv.cidx}"
  return out

/-- エントリの戻り値の型の最上位が Prod か -/
def returnsProd (env : Environment) (n : Name) : Bool :=
  match env.find? n with
  | some ci => ci.type.getForallBody.isAppOfArity ``Prod 2
  | none => false

def wrapper (env : Environment) (decls : NameMap IR.Decl) (e : Entry) : Array String := Id.run do
  let some d := decls.find? e.decl | return #[]
  let xs := d.params
  let mut out : Array String := #[s!"# entry: {e.decl}"]
  if xs.isEmpty then
    out := out ++ #[s!"def {e.ruby}", s!"  {constName e.decl}", "end"]
  else
    let ps := ", ".intercalate (xs.map (var ·.x)).toList
    out := out.push s!"def {e.ruby}({ps})"
    if returnsProd env e.decl then
      out := out ++ #[s!"  r = {methodName e.decl}({ps})", "  [r[1], r[2]]"]
    else
      out := out.push s!"  {methodName e.decl}({ps})"
    out := out.push "end"
  return out

def generate (env : Environment) (module : Name) (entries : Array Entry) (opts : Options) :
    Except String String := do
  let intMax := opts.intMax.getD Balas.intMax
  let a := analyze env (entries.map (·.decl)) intMax
  unless a.errors.isEmpty do
    throw ("変換できない宣言がある:\n" ++ "\n".intercalate (a.errors.toList.map ("  " ++ ·)))
  let decls : NameMap IR.Decl := a.decls.foldl (fun m d => m.insert d.name d) {}
  let mut fids : NameMap Nat := {}
  let mut k := 0
  for c in a.papTargets do
    fids := fids.insert c k
    k := k + 1
  let mut body : Array String := #[]
  for d in a.decls do
    let ls ← emitDecl decls fids opts d
    unless ls.isEmpty do
      body := body ++ ls
      body := body.push ""
  -- brt_apply が参照するので、クロージャがなくてもディスパッチャを置く
  body := body ++ (← dispatcher decls a.papTargets) ++ #[""]
  let consts := constOrder decls (a.decls.filterMap fun d =>
    match d with
    | .fdecl f xs .. => if xs.isEmpty then some f else none
    | _ => none)
  body := body.push "def balas_init_constants"
  for c in consts do
    body := body.push s!"  {constName c} = {methodName c}"
  body := body ++ #["end", "balas_init_constants", ""]
  for e in entries do
    body := body ++ wrapper env decls e
  let code := "\n".intercalate body.toList
  let header := #[
    s!"# Generated by Balas from {module} (Lean {Lean.versionString}). Do not edit.",
    s!"# entries: {", ".intercalate (entries.map fun e => s!"{e.decl}:{e.ruby}").toList}"]
  let header := header ++ (a.warnings.map ("# warning: " ++ ·))
  let rt := Runtime.render code (opts.intMax)
  let panic := if opts.panicContinue then "\n$brt_panic_continue = 1" else ""
  let enums := enumConsts env entries
  let parts := ["\n".intercalate header.toList, rt ++ panic,
    "\n".intercalate enums.toList, code]
  return "\n\n".intercalate (parts.filter (· != "")) ++ "\n"

end Balas.Emit
