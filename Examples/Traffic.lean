import Balas.Lib

/-! 信号機のサンプル（設計書 11.2）。「両方向が同時に赤以外にならない」を証明する。 -/

namespace Examples.Traffic

inductive Light | red | yellow | green
  deriving DecidableEq, Repr

structure S where
  ns : Light   -- 南北
  ew : Light   -- 東西
  t  : UInt8   -- 現在の表示を続けた tick 数
  deriving Repr

def init : S := ⟨.red, .red, 0⟩

/-- 1 tick 進める。青 10 tick、黄 3 tick で南北と東西を交互に切り替える -/
def advance (s : S) : S :=
  match s.ns, s.ew with
  | .green,  _       => if s.t ≥ 9 then ⟨.yellow, .red, 0⟩ else { s with t := s.t + 1 }
  | .yellow, _       => if s.t ≥ 2 then ⟨.red, .green, 0⟩ else { s with t := s.t + 1 }
  | .red,    .green  => if s.t ≥ 9 then ⟨.red, .yellow, 0⟩ else { s with t := s.t + 1 }
  | .red,    .yellow => if s.t ≥ 2 then ⟨.green, .red, 0⟩ else { s with t := s.t + 1 }
  | .red,    .red    => ⟨.green, .red, 0⟩

def step (s : S) (tick : Bool) : S × (Light × Light) :=
  let s' := if tick then advance s else s
  (s', (s'.ns, s'.ew))

def traffic : Balas.Machine S Bool (Light × Light) where
  init := init
  step := step

/-- 両方向の少なくとも一方は赤 -/
def Safe (s : S) : Prop := s.ns = .red ∨ s.ew = .red

theorem advance_safe (s : S) (h : Safe s) : Safe (advance s) := by
  obtain ⟨ns, ew, t⟩ := s
  cases ns <;> cases ew <;> simp only [Safe] at h <;> simp only [advance] <;>
    (try split) <;> simp [Safe] at *

theorem traffic_safe : ∀ s, Balas.Reachable traffic s → Safe s :=
  Balas.invariant Safe (by simp [Safe, traffic, init]) (by
    intro s i h
    cases i
    · simpa [traffic, step] using h
    · simpa [traffic, step] using advance_safe s h)

/-- シェルから経過 tick 数を読むためのエントリ -/
def tOf (s : S) : UInt8 := s.t

def lightNum : Light → Nat
  | .red => 0
  | .yellow => 1
  | .green => 2

instance : Balas.Show Light := ⟨fun l => (lightNum l).repr⟩
instance : Balas.Show S := ⟨fun s => Balas.Show.show s.ns ++ "," ++ Balas.Show.show s.ew ++ "," ++ s.t.toNat.repr⟩

/-- 差分テストのエントリ（balas test --trace） -/
def traceTraffic (seed : UInt32) (n : Nat) : String := Balas.trace traffic seed n

end Examples.Traffic
