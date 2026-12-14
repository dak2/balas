import Balas.Lib

/-!
キーボードの tap-hold のサンプル（設計書 13 章、M3）。
キーを押して `holdTicks` tick 以内に離せば tap、押し続ければ hold（修飾キー）になる。
1 tick ごとにキーが押されているかを入力として受け取る。

証明すること:
- `release_never_holds`: キーが離されている tick のあとは、決して hold 状態にならない（押しっぱなしにならない）
- `tap_hold_bounded`: 到達可能なすべての状態で、判定待ちの tick 数は `holdTicks` 以下
-/

namespace Examples.TapHold

def holdTicks : UInt8 := 20

inductive Phase | idle | pending | holding
  deriving DecidableEq, Repr

inductive Out | none | tap | holdOn | holdOff
  deriving DecidableEq, Repr

structure S where
  phase : Phase
  t : UInt8
  deriving Repr

def init : S := ⟨.idle, 0⟩

def step (s : S) (down : Bool) : S × Out :=
  match s.phase, down with
  | .idle,    false => (⟨.idle, 0⟩, .none)
  | .idle,    true  => (⟨.pending, 0⟩, .none)
  | .pending, true  =>
    if s.t ≥ holdTicks then (⟨.holding, 0⟩, .holdOn) else (⟨.pending, s.t + 1⟩, .none)
  | .pending, false => (⟨.idle, 0⟩, .tap)
  | .holding, true  => (⟨.holding, 0⟩, .none)
  | .holding, false => (⟨.idle, 0⟩, .holdOff)

def tapHold : Balas.Machine S Bool Out where
  init := init
  step := step

theorem release_never_holds (s : S) : (step s false).1.phase ≠ .holding := by
  obtain ⟨p, t⟩ := s
  cases p <;> simp [step]

/-- 判定待ちの tick 数は holdTicks を超えない -/
def Bounded (s : S) : Prop := s.phase = .pending → s.t.toNat ≤ holdTicks.toNat

theorem step_bounded (s : S) (i : Bool) (h : Bounded s) : Bounded (step s i).1 := by
  obtain ⟨p, t⟩ := s
  cases p <;> cases i <;> simp only [step] <;> (try split) <;>
    simp_all [Bounded, holdTicks, UInt8.le_iff_toNat_le, UInt8.toNat_add] <;> omega

theorem tap_hold_bounded : ∀ s, Balas.Reachable tapHold s → Bounded s :=
  Balas.invariant Bounded (by simp [Bounded, tapHold, init]) (fun s i h => step_bounded s i h)

def phaseNum : Phase → Nat
  | .idle => 0
  | .pending => 1
  | .holding => 2

def outNum : Out → Nat
  | .none => 0
  | .tap => 1
  | .holdOn => 2
  | .holdOff => 3

instance : Balas.Show S := ⟨fun s => (phaseNum s.phase).repr ++ "," ++ s.t.toNat.repr⟩
instance : Balas.Show Out := ⟨fun o => (outNum o).repr⟩

/-- 押している時間が偏るように入力を作る（tap と hold の両方が起きるように）。
状態を持たない乱数から作るので、押し続ける区間は `Gen` ではなく `trace` 側の乱数列に任せる -/
def keyDown (r : UInt32) : Bool := (r >>> 20) % 16 != 0

def tapHoldGen : Balas.Machine S UInt32 Out where
  init := init
  step s r := step s (keyDown r)

/-- 差分テストのエントリ（balas test --trace） -/
def traceTapHold (seed : UInt32) (n : Nat) : String := Balas.trace tapHoldGen seed n

end Examples.TapHold
