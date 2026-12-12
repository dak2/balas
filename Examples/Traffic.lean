/-! 信号機のサンプル（設計書 11.2）。安全性の証明は M2 で足す。 -/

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

/-- シェルから経過 tick 数を読むためのエントリ -/
def tOf (s : S) : UInt8 := s.t

end Examples.Traffic
