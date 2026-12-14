#!/usr/bin/env bash
# ホストでの step 時間とメモリの目安（NFR-05 / NFR-06 は実機で測る。ここでは最適化の前後比較と、
# 長時間実行でメモリが増え続けないことの確認に使う）
#   test/bench/run.sh <ruby コマンド> [steps]
set -euo pipefail
RUBY=${1:?ruby コマンドを指定する}
N=${2:-200000}
cd "$(dirname "$0")/../.."
mkdir -p build/bench
lake build Examples > /dev/null

gen() {
  local name=$1 opt=$2; shift 2
  lake exe balas build Examples.All --no-comments $opt "$@" -o "build/bench/$name.rb"
}

for variant in opt noopt; do
  flag=""; [ "$variant" = noopt ] && flag="--no-opt"
  gen "traffic_$variant" "$flag" --entry Examples.Traffic.init:m_init --entry Examples.Traffic.step:m_step
  gen "tap_hold_$variant" "$flag" --entry Examples.TapHold.init:m_init --entry Examples.TapHold.step:m_step
done

cat > build/bench/driver.rb <<RB
s = m_init
i = 0
while i < $N
  down = 1
  if i % 37 >= 30
    down = 0
  end
  r = m_step(s, down)
  s = r[0]
  i += 1
end
puts "done"
RB

now_ns() { date +%s%N; }
for name in traffic tap_hold; do
  for variant in opt noopt; do
    f="build/bench/${name}_${variant}_all.rb"
    cat "build/bench/${name}_${variant}.rb" build/bench/driver.rb > "$f"
    t0=$(now_ns)
    out=$(/usr/bin/time -f "%M" "$RUBY" "$f" 2> build/bench/rss.txt)
    t1=$(now_ns)
    rss=$(tail -1 build/bench/rss.txt)
    us=$(( (t1 - t0) / 1000 / N ))
    ns=$(( (t1 - t0) / N ))
    echo "$name ($variant): ${ns} ns/step over $N steps, max RSS ${rss} KB, output: $out"
  done
done
