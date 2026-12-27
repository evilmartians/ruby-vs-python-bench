#!/bin/bash
D=/data; RB=$D/ruby-bench; GEMS=$D/gems
export WARMUP_ITRS=5 MIN_BENCH_ITRS=5 MIN_BENCH_TIME=0
for b in railsbench lobsters shipit; do for mode in interp yjit; do for r in 1 2; do for v in o3 pgo-lto; do
  flag=""; [ $mode = yjit ] && flag=--yjit
  line=$(cd $RB/benchmarks/$b && GEM_HOME=$GEMS GEM_PATH=$GEMS PATH=$D/opt/$v/bin:$PATH OUT_CSV_PATH=/tmp/m.csv \
    $D/opt/$v/bin/ruby $flag -r/data/memprobe.rb benchmark.rb 2>&1 | grep MEMPROBE)
  echo "$b $mode r$r $v $line"
done; done; done; done
for v in o3 pgo-lto; do echo "empty $v $($D/opt/$v/bin/ruby -r/data/memprobe.rb -e 0 2>&1)"; done
