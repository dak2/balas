# Balas 実装計画

設計書「Balas 要件定義・詳細設計書」（以下、設計書）の M0〜M3 を、レビューしやすい小さな PR の列に分解したもの。
各ステップは「完了条件」を満たしてから次に進む。章番号・要件 ID は設計書のもの。

## 0. 方針

- **ツールチェイン**: `leanprover/lean4:v4.36.0`（2026-12 時点の最新安定版）に固定する（NFR-08）。Q-1 の確認結果次第で上げ下げする。
- **エントリ指定**: v1 は CLI の `--entry Decl:ruby_name` で指定する（Q-9）。属性 `@[balas_export]` は M1 以降に追加を検討。
- **UInt64 / USize の 2^63 以上**（Q-3）: v1 は「結果が `BRT_INT_MAX` を超えたら panic」とする。黙って誤った値を返さない（NFR-02）ことを優先し、ビットパターン表現は v2 で検討。
- **ランタイム brt は先に CRuby でテストする**。brt は PicoRuby で使える構文（`while` / `case` / `if` / トップレベル `def` / グローバル変数）だけで書き、同じテストをホストの picoruby でも流せるようにする。
- **生成コードは決定的**（NFR-03）。`HashMap` の走査順に依存せず、宣言は名前でソートしたうえで依存順に並べる。

## 1. リポジトリ構成

```
balas/
├── lean-toolchain
├── lakefile.lean            # lean_lib Balas, lean_exe balas
├── Balas.lean               # Balas.Lib を re-export（利用者が import する）
├── Balas/
│   ├── Lib/                 # Machine, Reachable, invariant, Gen, Show, trace（M2）
│   ├── Load.lean            # importModules + IR.findEnvDecl
│   ├── Analyze.lean         # 到達解析・対応検査・非末尾再帰検出
│   ├── Emit/Ruby.lean       # IR → Ruby
│   ├── Runtime.lean         # include_str で brt.rb を埋め込み、関数単位で切り出す
│   ├── Runtime/brt.rb       # ランタイム本体
│   └── Cli.lean             # build / test / doctor
├── Main.lean                # lake exe balas
├── examples/                # Fact.lean, Traffic.lean, TapHold.lean, Dispatch.lean
├── test/
│   ├── runtime/             # brt の単体テスト（CRuby minitest、のちに picoruby でも）
│   ├── golden/              # *.lean → *.rb のスナップショット
│   └── errors/              # 非対応入力 → 期待エラー
└── docs/PLAN.md
```

## 2. ステップ

### M0: PoC（fact と信号機がホストの picoruby で Lean と同じ出力）

| # | PR | 内容 | 完了条件 |
|---|----|------|----------|
| 0-1 | 雛形 + brt | lean-toolchain、lakefile、`Balas/Runtime/brt.rb`（Nat / Bool / 比較 / panic / tag）と CRuby 単体テスト、CI（Ruby テストのみ） | `ruby test/runtime/brt_test.rb` が通る |
| 0-2 | Q-1 の確認 | `Balas.Load`: モジュールを import し `IR.findEnvDecl` で宣言を取り、`IR.Decl` を `toString` でダンプする `balas dump` | `fact` と `Init` の宣言（`Nat.add` など extern）が取れる。第 7 章の表との差分を docs に記録 |
| 0-3 | Q-2 / Q-4 の確認 | ホストの picoruby をビルドし、`next`、三項演算子、グローバル変数、Symbol、`Array#dup`、`String#getbyte` / `byteslice`、64bit Integer を確認するスクリプト | 結果を docs に記録。使えない構文は brt と Emit の方針に反映 |
| 0-4 | Emit 最小版 | `vdecl` / `ret` / `case` / `ctor` / `proj` / `fap` / `lit` / `box` / `unbox`、inc/dec 無視、自己末尾呼び出し → `while`、名前のマングル（9.1） | `fact` の生成コードが設計書 9.2 の例と同形 |
| 0-5 | Analyze 最小版 | エントリからの到達解析（FR-02）、対応外の IR・extern で全件列挙してエラー（FR-03） | 非対応入力で出力が空、エラーに宣言名・extern 名・経路 |
| 0-6 | ラッパーと定数 | エントリのラッパー（FR-06、Prod を多重戻り値に展開）、列挙型のタグ定数（FR-07） | `traffic_step(s, i)` と `TRAFFIC_LIGHT_RED` が出る |
| 0-7 | M0 の受け入れ | `examples/Fact.lean`、`examples/Traffic.lean` を変換し、手書きの入力列で Lean の `#eval` 出力と picoruby の出力を比較するスクリプト | 両サンプルで出力が一致 |

### M1: 変換器（ゴールデンテストと異常系テストがすべて通る）

| # | 内容 | 状態 |
|---|------|------|
| 1-1 | join point（`jdecl` / `jmp`）を `__jp` 状態変数のループに（9.2） | 済（M0 で実装） |
| 1-2 | クロージャ: `pap` / `ap`、`brt_apply`、`__call` ディスパッチャ生成（9.4） | 済 |
| 1-3 | 定数: 引数 0 の宣言を `$c_` と `balas_init_constants` に（9.5） | 済（M0 で実装） |
| 1-4 | `set` / `setTag` / `uset` / `sset` / `sproj` / `uproj`、`isShared` / `reset` / `reuse` の保守的変換（第 7 章） | 済 |
| 1-5 | extern のインライン展開（UInt8〜UInt32、Char）と brt の残り（Int、UInt64、String、Array） | 済。`Examples/Ops.lean` で Lean と出力一致 |
| 1-6 | 使う brt 関数だけを出力（tree shaking） | 済（M0 で実装） |
| 1-7 | `balas doctor`（FR-13）、非末尾再帰の警告（FR-12）、宣言名コメント（FR-11）、`--panic` / `--int-max` / `--no-comments` | 済 |
| 1-8 | ゴールデンテスト（NFR-03 の決定性: 2 回生成してバイト一致も確認）と異常系テストを CI に | 済 |

M1 で分かったこと: `Nat.repr` は IR では `Nat.reprFast`（`Array`・`USize`・`Nat.pow` を使う）になる。対応表にある宣言は IR を持っていても brt で置き換えるようにした。

### M2: 検証（信号機の安全性を証明し、1,000 シードで出力が一致）

| # | 内容 | 状態 |
|---|------|------|
| 2-1 | `Balas.Lib`: `Machine` / `Reachable` / `invariant` | 済 |
| 2-2 | `Balas.Gen`（UInt32 の LCG）と組み込みインスタンス、`Balas.Show`、`Balas.trace` | 済（`Show` のメソッド名は予約語を避けて `str`） |
| 2-3 | `Examples/Traffic.lean` に `traffic_safe` の証明 | 済 |
| 2-4 | `balas test`: トレース関数（`UInt32 → Nat → String`）を Lean のインタプリタと生成 Ruby で実行し、最初に食い違うシードとステップを報告 | 済 |
| 2-5 | CI で FemtoRuby をビルドし差分テストを実行 | 済（1,000 シード × 200 ステップ、CRuby と FemtoRuby） |

### M3: 実機（RP2040 で差分テスト一致、step が 1ms 以内）

| # | 内容 | 状態 |
|---|------|------|
| 3-1 | tap-hold サンプルと「押しっぱなしにならない」の証明 | 済（ホストの差分テストも CRuby / FemtoRuby で一致） |
| 3-2 | `--device` モード: 同じ .mrb を実機で走らせシリアル出力を比較 | 実機待ち |
| 3-3 | NFR-04〜07 の計測（.mrb サイズ、step 時間、ヒープ推移、非末尾再帰の許容深さ = Q-7） | .mrb サイズは済（信号機 4.3KB）。ほかは実機待ち |

## 3. 実装上の要点（設計書からの補足）

- **IR の取得**: `importModules #[{module := m}] {}` の後、`Lean.IR.findEnvDecl env n`。extern 宣言は `Decl.extern` として返るので、`ExternAttrData` から名前を引いて brt の対応表と照合する。
- **自己末尾呼び出しの検出**: `vdecl x _ (fap self ys) (ret (var x))` の形。`ret` の直前に `dec` などが挟まる場合があるため、inc/dec を除去してから判定する。
- **case のタグ**: 型が `object` / `tobject` なら `brt_tag(x)`、スカラーなら値そのもの。`Bool` は `when 0` / `when 1`（Ruby の真偽値を使わない）。
- **変数名**: `x_N`、join point の引数も同じ名前空間なので衝突しない。
- **Nat 定数**: `lit (num n)` で n が `BRT_INT_MAX` を超えれば変換時エラー。

## 4. 未決事項の扱い

| Q | 確認するステップ | 確認できるまでの仮置き |
|---|------------------|------------------------|
| Q-1 | 0-2 | 確認済み（[FINDINGS.md](FINDINGS.md)） |
| Q-2 | 0-3 | 確認済み（[FINDINGS.md](FINDINGS.md)） |
| Q-3 | 1-5 | 2^63 以上は panic |
| Q-4 | 0-3 | 確認済み（[FINDINGS.md](FINDINGS.md)） |
| Q-5〜Q-8 | M3 | — |
| Q-9 | — | CLI 引数 |
| Q-10 | 済 | dak2/balas を作成済み |
