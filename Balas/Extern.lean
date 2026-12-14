import Lean

/-!
# Balas.Extern

`Nat.repr` や `Char.ofNat` のように IR を持つ宣言でも、表にあれば IR をたどらずに brt で置き換える
（`Nat.repr` の IR は `Array`・`USize`・`Nat.pow` を使う高速版で、そのままでは変換できないため）。

extern 対応表（設計書 10.2）。表にない extern を参照する宣言は変換時にエラーにする（FR-03）。
キーは Lean の宣言名。引数は、extern 宣言の仮引数のうち型が `erased` のものを除いて渡す。
-/

open Lean

namespace Balas

inductive ExternImpl where
  /-- brt の関数を呼ぶ -/
  | brt (fn : String)
  /-- 式をその場に展開する -/
  | inline (f : Array String → String)

namespace ExternImpl

def apply (impl : ExternImpl) (args : Array String) : String :=
  match impl with
  | .brt fn => s!"{fn}({", ".intercalate args.toList})"
  | .inline f => f args

end ExternImpl

private def a0 (xs : Array String) : String := xs[0]?.getD "0"
private def a1 (xs : Array String) : String := xs[1]?.getD "0"

private def bin (op : String) : ExternImpl := .inline fun xs => s!"({a0 xs} {op} {a1 xs})"
private def masked (op : String) (m : Nat) : ExternImpl :=
  .inline fun xs => s!"(({a0 xs} {op} {a1 xs}) & {m})"
private def cmp (op : String) : ExternImpl := .inline fun xs => s!"brt_bool({a0 xs} {op} {a1 xs})"
private def ident : ExternImpl := .inline fun xs => a0 xs
private def mask (m : Nat) : ExternImpl := .inline fun xs => s!"({a0 xs} & {m})"

/-- 固定幅整数の型名とビット幅。USize は 32bit として扱う（設計書 第 8 章） -/
def fixedWidths : List (String × Nat) :=
  [("UInt8", 8), ("UInt16", 16), ("UInt32", 32), ("USize", 32), ("UInt64", 64)]

private def fixedEntries : List (Name × ExternImpl) := Id.run do
  let mut es : List (Name × ExternImpl) := []
  for (t, bits) in fixedWidths do
    let m := 2 ^ bits - 1
    let n (s : String) : Name := .str (.str .anonymous t) s
    let common : List (String × ExternImpl) := [
      ("div", .brt "brt_udiv"), ("mod", .brt "brt_umod"),
      ("land", bin "&"), ("lor", bin "|"), ("xor", bin "^"),
      ("decEq", cmp "=="), ("decLt", cmp "<"), ("decLe", cmp "<="),
      ("toNat", ident), ("ofNatLT", ident), ("ofNatCore", ident)]
    let specific : List (String × ExternImpl) :=
      if bits == 64 then [
        ("add", .brt "brt_u64_add"), ("sub", .brt "brt_u64_sub"), ("mul", .brt "brt_u64_mul"),
        ("shiftLeft", .brt "brt_u64_shiftl"), ("shiftRight", .brt "brt_u64_shiftr"),
        ("ofNat", .brt "brt_u64_of_nat")]
      else [
        ("add", masked "+" m), ("sub", masked "-" m),
        ("mul", if bits ≤ 16 then masked "*" m else .brt "brt_u32_mul"),
        ("shiftLeft", .inline fun xs => s!"(({a0 xs} << ({a1 xs} % {bits})) & {m})"),
        ("shiftRight", .inline fun xs => s!"({a0 xs} >> ({a1 xs} % {bits}))"),
        ("complement", .inline fun xs => s!"({a0 xs} ^ {m})"),
        ("neg", .inline fun xs => s!"((0 - {a0 xs}) & {m})"),
        ("ofNat", mask m)]
    for (op, impl) in common ++ specific do
      es := (n op, impl) :: es
    -- 幅の変換（toUInt8 など）
    for (t', bits') in fixedWidths do
      if t' != t then
        let impl := if bits' < bits then mask (2 ^ bits' - 1) else ident
        es := (n ("to" ++ t'), impl) :: es
  return es

private def brtEntries : List (String × String) := [
  ("Nat.add", "brt_nat_add"), ("Nat.sub", "brt_nat_sub"), ("Nat.mul", "brt_nat_mul"),
  ("Nat.div", "brt_nat_div"), ("Nat.mod", "brt_nat_mod"), ("Nat.pred", "brt_nat_pred"),
  ("Nat.decEq", "brt_nat_dec_eq"), ("Nat.decLt", "brt_nat_dec_lt"), ("Nat.decLe", "brt_nat_dec_le"),
  ("Nat.beq", "brt_nat_dec_eq"), ("Nat.blt", "brt_nat_dec_lt"), ("Nat.ble", "brt_nat_dec_le"),
  ("Nat.land", "brt_nat_land"), ("Nat.lor", "brt_nat_lor"), ("Nat.xor", "brt_nat_xor"),
  ("Nat.shiftLeft", "brt_nat_shiftl"), ("Nat.shiftRight", "brt_nat_shiftr"),
  ("Nat.repr", "brt_nat_repr"), ("Nat.reprFast", "brt_nat_repr"),
  ("Int.add", "brt_int_add"), ("Int.sub", "brt_int_sub"), ("Int.mul", "brt_int_mul"),
  ("Int.neg", "brt_int_neg"), ("Int.ofNat", "brt_int_of_nat"), ("Int.toNat", "brt_int_to_nat"), ("Int.natAbs", "brt_int_nat_abs"),
  ("Int.decEq", "brt_int_dec_eq"), ("Int.decLt", "brt_int_dec_lt"), ("Int.decLe", "brt_int_dec_le"),
  ("Char.ofNat", "brt_char_of_nat"),
  ("String.append", "brt_str_append"), ("String.push", "brt_str_push"),
  ("String.length", "brt_str_length"), ("String.decEq", "brt_str_dec_eq"),
  ("Array.mkEmpty", "brt_array_mk_empty"), ("Array.emptyWithCapacity", "brt_array_mk_empty"),
  ("Array.push", "brt_array_push"), ("Array.size", "brt_array_size"),
  ("Array.get!Internal", "brt_array_get_bang"), ("Array.get!InternalBorrowed", "brt_array_get_bang"),
  ("Array.getInternalBorrowed", "brt_array_get"), ("Array.set!", "brt_array_set_bang"),
  ("Array.uget", "brt_array_get"), ("Array.uset", "brt_array_set"),
  ("Array.getInternal", "brt_array_get"), ("Array.fget", "brt_array_get"),
  ("Array.fset", "brt_array_set"), ("Array.set", "brt_array_set"),
  ("panicCore", "brt_panic_fn"), ("dbgTrace", "brt_dbg_trace")]

def externTable : NameMap ExternImpl := Id.run do
  let mut m : NameMap ExternImpl := {}
  for (n, fn) in brtEntries do
    m := m.insert n.toName (.brt fn)
  for (n, impl) in fixedEntries do
    m := m.insert n impl
  -- Char は UInt32 と同じ表現
  m := m.insert `Char.val ident
  m := m.insert `Char.ofUInt8 ident
  return m

def findExtern? (n : Name) : Option ExternImpl := externTable.find? n

/-- 対応表の宣言名（doctor 用） -/
def supportedExterns : Array Name :=
  let ns := brtEntries.map (·.1.toName) ++ fixedEntries.map (·.1) ++ [`Char.val, `Char.ofUInt8]
  ns.toArray.qsort (·.toString < ·.toString)

end Balas
