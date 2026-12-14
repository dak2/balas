import Balas.Lib.Machine

/-!
# Balas.Lib.Trace

差分テスト（設計書 11.3、FR-09）のための入力生成と文字列化。
入力の生成も結果の文字列化も Lean で書き、Balas が一緒に Ruby に変換する。
こうすると、入力列を Ruby に受け渡す仕組みを作らずに、シードだけで両側を同じに動かせる。
-/

namespace Balas

/-- 線形合同法（Numerical Recipes の定数） -/
def lcg (s : UInt32) : UInt32 := s * 1664525 + 1013904223

/-- 乱数の 1 語から入力を作る -/
class Gen (α : Type) where
  gen : UInt32 → α

instance : Gen Bool := ⟨fun r => (r >>> 16) % 2 == 1⟩
instance : Gen UInt8 := ⟨fun r => (r >>> 8).toUInt8⟩
instance : Gen UInt16 := ⟨fun r => (r >>> 8).toUInt16⟩
instance : Gen UInt32 := ⟨fun r => r⟩
/-- Nat は 0〜999 -/
instance : Gen Nat := ⟨fun r => (r >>> 8).toNat % 1000⟩

/-- v1 対応の String extern だけで書ける文字列化（`Repr` は `Format` を使うので変換対象にしない） -/
class Show (α : Type) where
  show : α → String

instance : Show Bool := ⟨fun b => if b then "1" else "0"⟩
instance : Show Nat := ⟨Nat.repr⟩
instance : Show UInt8 := ⟨fun x => x.toNat.repr⟩
instance : Show UInt16 := ⟨fun x => x.toNat.repr⟩
instance : Show UInt32 := ⟨fun x => x.toNat.repr⟩
instance [Show α] [Show β] : Show (α × β) := ⟨fun (a, b) => "(" ++ Show.show a ++ " " ++ Show.show b ++ ")"⟩

/-- seed から決定的に入力を作り、n ステップ分の「状態 出力」を 1 行ずつ文字列にする -/
def trace [Gen ι] [Show σ] [Show ο] (m : Machine σ ι ο) (seed : UInt32) (n : Nat) : String :=
  go m.init (lcg seed) n ""
where
  go (s : σ) (r : UInt32) : Nat → String → String
    | 0, acc => acc
    | k + 1, acc =>
      let (s', o) := m.step s (Gen.gen r)
      go s' (lcg r) k (acc ++ Show.show s' ++ " " ++ Show.show o ++ "\n")

end Balas
