/-! extern の対応表（設計書 10.2）を一通り使うサンプル。
`report seed` の文字列を Lean ネイティブと生成 Ruby で比べる。 -/

namespace Examples.Ops

def showInt (i : Int) : String :=
  if i < 0 then "-" ++ (Int.toNat (-i)).repr else i.toNat.repr

def u8 (a b : UInt8) : String :=
  s!"{(a + b).toNat} {(a - b).toNat} {(a * b).toNat} {(a / b).toNat} {(a % b).toNat} " ++
  s!"{(a &&& b).toNat} {(a ||| b).toNat} {(a ^^^ b).toNat} {(a <<< b).toNat} {(a >>> b).toNat} " ++
  s!"{(~~~a).toNat} {decide (a < b)} {decide (a ≤ b)} {decide (a = b)} {a.toUInt32.toNat} {(b.toUInt16 * 300).toUInt8.toNat}"

def u16 (a b : UInt16) : String :=
  s!"{(a + b).toNat} {(a - b).toNat} {(a * b).toNat} {(a / b).toNat} {(a % b).toNat} {(a <<< b).toNat} {(~~~a).toNat}"

def u32 (a b : UInt32) : String :=
  s!"{(a + b).toNat} {(a - b).toNat} {(a * b).toNat} {(a / b).toNat} {(a % b).toNat} {(a <<< b).toNat} {(a >>> b).toNat} {(~~~a).toNat}"

/-- UInt64 は v1 では 2^63 未満の値だけを扱う -/
def u64 (a b : UInt64) : String :=
  s!"{(a + b).toNat} {(a * b).toNat} {(a / b).toNat} {(a % b).toNat} {(a &&& b).toNat} {(a >>> 3).toNat}"

def nat (a b : Nat) : String :=
  s!"{a + b} {a - b} {b - a} {a * b} {a / b} {a % b} {a / 0} {a % 0} {a &&& b} {a ||| b} {a ^^^ b} " ++
  s!"{a <<< 3} {a >>> 2} {decide (a < b)} {decide (a ≤ b)} {a == b} {a.pred}"

def int (a b : Int) : String :=
  s!"{showInt (a + b)} {showInt (a - b)} {showInt (a * b)} {showInt (-a)} {(a - b).toNat} {decide (a < b)} {decide (a ≤ b)} {decide (a = b)}"

def str (n : Nat) : String :=
  let s := "aあ" ++ n.repr
  let s := s.push 'z'
  let s := s.push (Char.ofNat (0x3040 + n % 64))
  s!"{s} {s.length} {decide (s = "aあ1z")}"

def arr (n : Nat) : String := Id.run do
  let mut a : Array Nat := #[]
  for i in [0:n % 7 + 1] do
    a := a.push (i * n)
  let b := a.set! 0 99
  s!"{a.size} {a[0]!} {b[0]!} {a[a.size - 1]!} {a.getD 100 7}"

/-- 線形合同法で seed から値を作る -/
def lcg (s : UInt32) : UInt32 := s * 1664525 + 1013904223

def report (seed : Nat) : String :=
  let r1 := lcg (UInt32.ofNat seed)
  let r2 := lcg r1
  let r3 := lcg r2
  let a8 := r1.toUInt8
  let b8 := (r2 % 9).toUInt8
  let a := r1.toNat % 100000
  let b := r2.toNat % 1000
  String.intercalate " | " [
    u8 a8 (b8 + 1), u8 a8 0,
    u16 r1.toUInt16 (r2 % 17).toUInt16,
    u32 r1 r2, u32 r1 0,
    u64 r1.toUInt64 (r3 % 1000 + 1).toUInt64,
    nat a b, int (Int.ofNat a - 50000) (Int.ofNat b - 500),
    str seed, arr seed]

end Examples.Ops
