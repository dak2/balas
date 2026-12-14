/-! Balas が変換できない宣言（異常系テスト用、FR-03）。 -/

namespace Examples.Errors

def useFloat (x : Float) : Float := x * 2.5

def bigLit (n : Nat) : Nat := n + 100000000000000000000

@[extern "balas_test_missing"] opaque missing : Nat → Nat

def useMissing (n : Nat) : Nat := missing n + 1

/-- 到達するすべての問題を列挙すること（最初の 1 件で止まらない）の確認 -/
def many (n : Nat) : Nat := useMissing n + bigLit n

end Examples.Errors
