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
