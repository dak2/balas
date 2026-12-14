# Balas

Lean 4 で書いて性質を証明した純粋な状態機械を、PicoRuby（mruby/c VM）で動く Ruby ソースに変換するコンパイラ。

名前はバラスルビー（ルビーと誤認されてきた赤い spinel）に由来する。見た目は Ruby、中身は証明済みの Lean。

> 開発中（M2 まで完了）。実装計画は [docs/PLAN.md](docs/PLAN.md)、未決事項の確認結果は [docs/FINDINGS.md](docs/FINDINGS.md)。

## 使い方

```lean
import Balas.Lib

def traffic : Balas.Machine S Bool (Light × Light) := ⟨init, step⟩

theorem traffic_safe : ∀ s, Balas.Reachable traffic s → Safe s :=
  Balas.invariant Safe (by ...) (by ...)

def traceTraffic (seed : UInt32) (n : Nat) : String := Balas.trace traffic seed n
```

```sh
lake exe balas build Traffic --entry Traffic.step:traffic_step --entry Traffic.init:traffic_init -o build/traffic.rb
lake exe balas test Traffic --trace Traffic.traceTraffic --seeds 1000 --steps 200 --ruby picoruby
lake exe balas doctor Traffic --entry Traffic.step
```

## 構成

| パス | 内容 |
|------|------|
| `Balas/Load.lean` | `.olean` から λRC IR を取り出す |
| `Balas/Runtime/brt.rb` | ランタイム brt（Lean の extern の Ruby 実装） |
| `Examples/` | 変換対象のサンプル |
| `test/runtime/` | brt の単体テスト |

## 開発

```sh
lake build
lake build Examples
lake exe balas dump Examples.Fact Examples.Fact.fact   # IR を表示
test/m0/run.sh [ruby|picoruby]                        # サンプルの出力を Lean と比較
test/golden/run.sh [--update]                         # ゴールデンテスト
test/errors/run.sh                                    # 異常系テスト
test/runtime/run.sh                                   # brt の単体テスト（引数で picoruby も可）
```
