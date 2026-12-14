#!/usr/bin/env bash
# brt の単体テスト。  test/runtime/run.sh [ruby コマンド]
set -euo pipefail
RUBY=${1:-ruby}
cd "$(dirname "$0")/../.."
mkdir -p build
cat Balas/Runtime/brt.rb test/runtime/brt_check.rb > build/brt_check_all.rb
out=$("$RUBY" build/brt_check_all.rb)
echo "$out"
echo "$out" | grep -q ", 0 failed"
