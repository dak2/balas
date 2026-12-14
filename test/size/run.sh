#!/usr/bin/env bash
# NFR-04: サンプルの .mrb サイズ（ランタイム込み）を測る。信号機は 20KB 以下であること。
#   test/size/run.sh <mrbc のパス>
set -euo pipefail
MRBC=${1:?mrbc のパスを指定する}
cd "$(dirname "$0")/../.."
mkdir -p build/size
lake build Examples > /dev/null
lake exe balas build Examples.All --no-comments \
  --entry Examples.Traffic.init:traffic_init --entry Examples.Traffic.step:traffic_step \
  -o build/size/traffic.rb
lake exe balas build Examples.All --no-comments \
  --entry Examples.TapHold.init:tap_hold_init --entry Examples.TapHold.step:tap_hold_step \
  -o build/size/tap_hold.rb
status=0
for name in traffic tap_hold; do
  "$MRBC" -o "build/size/$name.mrb" "build/size/$name.rb"
  rb=$(wc -c < "build/size/$name.rb")
  mrb=$(wc -c < "build/size/$name.mrb")
  echo "$name: .rb ${rb} bytes, .mrb ${mrb} bytes"
done
traffic=$(wc -c < build/size/traffic.mrb)
if [ "$traffic" -gt 20480 ]; then echo "NFR-04 FAIL: traffic.mrb is ${traffic} bytes (> 20KB)"; status=1; else echo "NFR-04 ok"; fi
exit $status
