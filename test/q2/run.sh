#!/usr/bin/env bash
# Q-2: 生成コードと brt が使う Ruby の機能が、指定した処理系で使えるかを確かめる
#   test/q2/run.sh <ruby コマンド>
RUBY=${1:-ruby}
cd "$(dirname "$0")"
for f in *.rb; do
  out=$(timeout 20 "$RUBY" "$f" 2>&1 | tail -3 | tr '\n' ' ')
  printf '%-20s %s\n' "${f%.rb}" "$out"
done
