#!/usr/bin/env bash
# pidigits N, interleaved rounds over four builds; prints seconds and the 1-minute load.
cd "$(dirname "$0")/../../.."
N=${1:-10000}; ROUNDS=${2:-5}
P=benchmarksgame/programs/pidigits-ruby-1.rb
B="opt/ruby-master-fresh/bin/ruby opt/ruby-master-gmpconv/bin/ruby opt/ruby-master-bigdiv/bin/ruby /opt/homebrew/opt/ruby/bin/ruby"
for r in $(seq "$ROUNDS"); do
  for b in $B; do
    t0=$(python3 -c 'import time; print(time.monotonic())')
    "$b" "$P" "$N" > /dev/null
    t1=$(python3 -c 'import time; print(time.monotonic())')
    printf "%s\t%s\t%.2f\t%s\n" "$r" "$b" "$(echo "$t1 - $t0" | bc)" "$(sysctl -n vm.loadavg | awk '{print $2}')"
  done
done
