/-! 末尾再帰のサンプル（設計書 9.2） -/

namespace Examples.Fact

def fact : Nat → Nat → Nat
  | 0,     acc => acc
  | n + 1, acc => fact n (acc * (n + 1))

end Examples.Fact
