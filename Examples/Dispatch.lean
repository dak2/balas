/-! クロージャを使うイベントディスパッチのサンプル（設計書 9.4）。
`@[noinline]` でクロージャが特殊化で消えないようにしている。 -/

namespace Examples.Dispatch

structure Handler where
  onKey : Nat → UInt8 → Nat

/-- 部分適用（pap）で 1 引数だけ渡したクロージャを作る -/
def addScaled (k : Nat) (acc : Nat) (x : UInt8) : Nat := acc + k * x.toNat

/-- クロージャを返す関数。適用すると、さらに関数を返す（過剰適用の確認） -/
@[noinline] def adder (k : Nat) : Nat → Nat → Nat := fun a b => a + b * k

@[noinline] def pick (mode : Nat) : Handler :=
  match mode % 3 with
  | 0 => ⟨addScaled 1⟩
  | 1 => ⟨addScaled 7⟩
  | _ => ⟨fun acc x => acc / 2 + x.toNat⟩

@[noinline] def applyTwice (f : Nat → Nat) (n : Nat) : Nat := f (f n)

/-- 状態は（モード, 累積値）。入力のキーコードを、モードごとのハンドラで畳み込む -/
def step (s : Nat × Nat) (x : UInt8) : (Nat × Nat) × Nat :=
  let h := pick s.1
  let acc := h.onKey s.2 x % 1000003
  let acc := applyTwice (adder (x.toNat % 5) 3) acc % 1000003
  ((s.1 + 1, acc), acc)

def init : Nat × Nat := (0, 1)

end Examples.Dispatch
