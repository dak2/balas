#!/usr/bin/env bash
# ゴールデンテスト: サンプルの生成 Ruby をスナップショット（test/golden/*.rb）と比べる。
#   test/golden/run.sh           比較する
#   test/golden/run.sh --update  スナップショットを書き換える
set -euo pipefail
cd "$(dirname "$0")/../.."
UPDATE=${1:-}
mkdir -p build/golden
lake build Examples > /dev/null

gen() {
  local name=$1; shift
  lake exe balas build Examples.All "$@" -o "build/golden/$name.rb"
}

gen fact --entry Examples.Fact.fact:fact
gen traffic --entry Examples.Traffic.init:traffic_init --entry Examples.Traffic.step:traffic_step \
  --entry Examples.Traffic.tOf:traffic_t
gen dispatch --entry Examples.Dispatch.init:dispatch_init --entry Examples.Dispatch.step:dispatch_step
gen fact_options --entry Examples.Fact.fact:fact --no-comments --panic=continue --int-max 1000000

status=0
for f in build/golden/*.rb; do
  name=$(basename "$f")
  if [ "$UPDATE" = "--update" ]; then
    cp "$f" "test/golden/$name"
  elif [ ! -f "test/golden/$name" ]; then
    echo "missing snapshot: test/golden/$name"
    status=1
  elif ! diff -u "test/golden/$name" "$f"; then
    status=1
  fi
done
[ $status -eq 0 ] && echo "golden: ok"
exit $status
