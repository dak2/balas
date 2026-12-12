import Examples.All

/-! M0 の受け入れ確認: Lean ネイティブ実行の出力。test/m0/driver.rb と同じ形式で出す。 -/

open Examples

def lightNum : Traffic.Light → Nat
  | .red => 0
  | .yellow => 1
  | .green => 2

def main : IO Unit := do
  for n in [0, 1, 5, 10, 20] do
    IO.println s!"fact {n} = {Fact.fact n 1}"
  let mut s := Traffic.init
  for i in List.range 60 do
    let (s', (a, b)) := Traffic.step s (i % 7 != 3)
    s := s'
    IO.println s!"step {i}: {lightNum a} {lightNum b} {Traffic.tOf s'}"
