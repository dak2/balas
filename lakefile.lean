import Lake
open Lake DSL

package balas

lean_lib Balas

/-- 変換対象のサンプル（テストとドキュメント用） -/
lean_lib Examples where
  globs := #[.submodules `Examples]

@[default_target]
lean_exe balas where
  root := `Main
  supportInterpreter := true

/-- M0 の受け入れ確認用（Lean ネイティブ側の出力） -/
lean_exe m0expected where
  root := `Test.M0
