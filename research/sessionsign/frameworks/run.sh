#!/bin/zsh
# Usage: run.sh [rounds] [mode...]   Times bench.rb on ruby/openssl master and on the patched gem,
# alternating, one process each per mode and round. Output: out/<mode>-<variant>-<round>.txt
H=${0:A:h}; B=$H/../../..; SS=$H/..
R=${RUBY:-$B/opt/ruby-master-fresh/bin/ruby}
export GEM_HOME=$H/gems GEM_PATH=$H/gems:$B/opt/gems-8b26712bad
PATCHED=(-I $SS/openssl-gem/lib -I $SS/build/patched)
MASTER=(-I $SS/openssl-gem-master/lib -I $SS/build/base)
ROUNDS=${1:-3}; shift 2>/dev/null; MODES=($@); (( $#MODES )) || MODES=(interp yjit)
O=${OUT:-$H/out}; mkdir -p $O
for round in $(seq 1 $ROUNDS); do
  for mode in $MODES; do
    flag=(); [ $mode = yjit ] && flag=(--yjit); [ $mode = zjit ] && flag=(--zjit)
    order=(master patched); [ $((round % 2)) = 0 ] && order=(patched master)
    for v in $order; do
      [ $v = patched ] && inc=($PATCHED) || inc=($MASTER)
      f=$O/$mode-$v-$round.txt
      { uptime; $R $flag $inc $H/bench.rb; } > $f 2>&1
    done
  done
done
