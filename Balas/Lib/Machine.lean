/-!
# Balas.Lib.Machine

状態機械と不変条件（設計書 11.1）。証明用の定義だけを持ち、実行時には何も残さない。
-/

namespace Balas

/-- 状態 `σ`、入力 `ι`、出力 `ο` の状態機械 -/
structure Machine (σ ι ο : Type) where
  init : σ
  step : σ → ι → σ × ο

/-- 初期状態から入力列で到達できる状態 -/
inductive Reachable (m : Machine σ ι ο) : σ → Prop
  | init : Reachable m m.init
  | step {s} (i : ι) : Reachable m s → Reachable m (m.step s i).1

/-- 初期状態で成り立ち、step で保たれる性質は、到達可能な全状態で成り立つ -/
theorem invariant {m : Machine σ ι ο} (P : σ → Prop)
    (h0 : P m.init) (hs : ∀ s i, P s → P (m.step s i).1) :
    ∀ s, Reachable m s → P s := by
  intro s h
  induction h with
  | init => exact h0
  | step i _ ih => exact hs _ i ih

end Balas
