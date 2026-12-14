#!/usr/bin/env bash
# 異常系テスト（FR-03）: 変換できない入力ではエラー終了し、出力ファイルを作らないこと。
set -uo pipefail
cd "$(dirname "$0")/../.."
mkdir -p build/errors
lake build Examples > /dev/null || exit 1
fail=0

# expect_error <名前> <期待する文字列...> -- <balas build の引数...>
expect_error() {
  local name=$1; shift
  local wants=()
  while [ "$1" != "--" ]; do wants+=("$1"); shift; done
  shift
  local out="build/errors/$name.rb"
  rm -f "$out"
  local err
  err=$(lake exe balas build Examples.Errors "$@" -o "$out" 2>&1)
  local code=$?
  if [ $code -ne 1 ]; then echo "FAIL $name: exit code $code"; fail=1; fi
  if [ -e "$out" ]; then echo "FAIL $name: output was written"; fail=1; fi
  for w in "${wants[@]}"; do
    if ! grep -qF -- "$w" <<< "$err"; then
      echo "FAIL $name: missing '$w' in:"; echo "$err"; fail=1
    fi
  done
  [ $fail -eq 0 ] && echo "ok $name"
}

expect_error float "useFloat" "float" -- --entry Examples.Errors.useFloat:f
expect_error literal "BRT_INT_MAX" -- --entry Examples.Errors.bigLit:f
expect_error extern "Examples.Errors.missing: 対応していない extern" "Examples.Errors.useMissing → Examples.Errors.missing" \
  -- --entry Examples.Errors.useMissing:f
expect_error many "Examples.Errors.missing" "BRT_INT_MAX" -- --entry Examples.Errors.many:f
expect_error int_max "BRT_INT_MAX（1000）" -- --entry Examples.Errors.bigLit:f --int-max 1000

# --int-max を超えると実行時に panic する
RUBY=${1:-ruby}
lake exe balas build Examples.Fact --entry Examples.Fact.fact:fact --int-max 1000 -o build/errors/small.rb
echo 'begin; fact(10, 1); puts "no panic"; rescue => e; puts e.message; end' >> build/errors/small.rb
msg=$("$RUBY" build/errors/small.rb)
if grep -q "balas panic: Nat overflow" <<< "$msg"; then echo "ok int_max_runtime"; else echo "FAIL int_max_runtime: $msg"; fail=1; fi

exit $fail
