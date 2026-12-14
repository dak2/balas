# 未決事項の確認結果

設計書 第 14 章の Q-1〜Q-10 のうち、M0 で確認できたもの。CI（`.github/workflows/ci.yml`）で再現できる。

## Q-1: `.olean` から IR が取れるか → 取れる

`leanprover/lean4:v4.36.0` で、`importModules` + `Lean.IR.findEnvDecl` により利用者の宣言も `Init` の extern（`Nat.add` など）も取れる。`lake exe balas dump` で確認できる。

設計書 第 7 章の表からの差分:

- `IRType` に `tagged`（スカラーを入れたタグ付きポインタ）と `void` がある。どちらも Integer として扱う
- `IRType.irrelevant` は `erased`、`Arg.irrelevant` は `Arg.erased` に改名
- `FnBody.mdata` はなくなった
- 構造体の初期化は `ctor_0.0.3[S.mk]`（オブジェクト 0・usize 0・スカラー 3 バイト）で領域だけ確保し、`sset` で埋める形が多い
- 構造体の更新は `isShared` で分岐し、共有されていなければ `sset` で破壊的に更新する。Balas は `isShared` を常に 1 にするので、常に新しく作る側を通る
- 閉じた項は `foo._closed_0` のような引数 0 の宣言に括り出される（定数として扱う）

## Q-2: FemtoRuby（mruby/c VM）で使える機能

PicoRuby の既定の VM は現在 mruby で、mruby/c VM 版は **FemtoRuby**（`rake femtoruby:prod`、バイナリは `bin/femtoruby`）。設計書の前提に合わせて FemtoRuby で確認した（picoruby `98b5809`、`test/picoruby/balas-femtoruby.rb`）。

| 機能 | 結果 |
|------|------|
| `case` 内の `next` | 使える（生成コードでは使っていない） |
| 三項演算子 | 使える |
| グローバル変数、トップレベル定数 | 使える |
| Symbol | 使える |
| `Array#dup`、`Array#+`、`Array#[start, len]` | 使える |
| `String#bytesize` / `getbyte` / `byteslice` | 使える |
| `Integer#chr` による連結 | 使える |
| 多重代入、`return a, b` | 使える |
| `raise` / `rescue`、`is_a?` | 使える |
| ラムダ（`->(x) { }`） | **使えない**（Unimplemented opcode）。panic フックは pap かメソッドで登録する |
| 64bit Integer の桁あふれ | **黙って折り返す**（`2^63 - 1 + 1` が負になる）。brt の事前検査が必要という前提どおり |
| `Integer#to_s`（文字列補間を含む） | **16 桁以上が切り詰められる**（`2432902008176640000` → `243290200817664`）。brt の `Nat.repr` は自前で 10 進変換する |
| 末尾でない再帰の深さ | **60 段程度で止まる**（ホストの既定設定）。Q-7 の実機計測でも小さい前提で FR-12 の閾値を決める |

## Q-4: R2P2 の配布ビルドは 64bit Integer か → はい

picoruby の `build_config/r2p2-femtoruby-pico*.rb` はすべて `PICORB_INT64` を定義している。

## Q-10: リポジトリ名

`dak2/balas` を作成済み。

## NFR-04: .mrb のサイズ

`test/size/run.sh`（FemtoRuby ビルドの `mrbc`、`--no-comments`、ランタイム込み）:

| サンプル | .rb | .mrb |
|----------|-----|------|
| 信号機（init / step） | 4,038 バイト | 3,201 バイト |
| tap-hold（init / step） | 3,626 バイト | 3,271 バイト |

信号機は目標の 20KB を大きく下回る（最適化前は 4,284 バイト）。

## ホストでの step 時間とメモリ（NFR-05 / NFR-06 の目安）

`test/bench/run.sh`（GitHub Actions の ubuntu-latest、FemtoRuby、`--no-comments`）。実機の値ではないので、
最適化の前後比較と、メモリが増え続けないことの確認にだけ使う。

| サンプル | 最適化あり | 最適化なし（`--no-opt`） |
|----------|------------|--------------------------|
| 信号機 | 1,644 ns/step | 2,744 ns/step |
| tap-hold | 1,063 ns/step | 1,880 ns/step |

20 万ステップと 200 万ステップで最大 RSS はどちらも約 2.7MB で、増え続けない（NFR-06 の目安）。

最適化（`Balas.Opt`）は、`isShared` を常に 1 とすることで決して通らなくなる分岐を消し、1 か所からしか飛ばない
join point を展開する。信号機の `advance` は `__jp` のループがなくなり、ただの `case` になった。
