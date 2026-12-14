#!/usr/bin/env bash
# M0 の受け入れ確認。Lean ネイティブの出力と、生成 Ruby の出力を比べる。
#   test/m0/run.sh [ruby コマンド]   （既定は ruby。picoruby のパスも渡せる）
set -euo pipefail
RUBY=${1:-ruby}
mkdir -p build
lake build Examples m0expected
lake exe m0expected > build/m0_expected.txt
lake exe balas build Examples.All \
  --entry Examples.Fact.fact:fact \
  --entry Examples.Traffic.init:traffic_init \
  --entry Examples.Traffic.step:traffic_step \
  --entry Examples.Traffic.tOf:traffic_t \
  --entry Examples.Dispatch.init:dispatch_init \
  --entry Examples.Dispatch.step:dispatch_step \
  --entry Examples.Ops.report:ops_report \
  -o build/m0.rb
cat build/m0.rb test/m0/driver.rb > build/m0_all.rb
"$RUBY" build/m0_all.rb > build/m0_actual.txt
diff -u build/m0_expected.txt build/m0_actual.txt
echo "M0: outputs match ($RUBY)"
