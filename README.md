# Balas

Lean 4 で書いて性質を証明した純粋な状態機械を、PicoRuby（mruby/c VM）で動く Ruby ソースに変換するコンパイラ。

名前はバラスルビー（ルビーと誤認されてきた赤い spinel）に由来する。見た目は Ruby、中身は証明済みの Lean。

> 開発中（M0）。実装計画は [docs/PLAN.md](docs/PLAN.md)。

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
test/runtime/run.sh                                   # brt の単体テスト（引数で picoruby も可）
```
