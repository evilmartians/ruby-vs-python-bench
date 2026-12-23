#!/bin/zsh
# Patch 3 counters (not timing): ruby-bench lobsters, railsbench, shipit with --zjit --zjit-stats on
# stock 8c579c076a and on 8c579c076a + the patch. Prints send_fallback_send_megamorphic and
# dynamic_send_count per iteration (ruby-bench's ZJIT_BENCH_STATS) and the full stats at exit.
# Gems go to one GEM_HOME shared by both builds (same ABI). Usage: zjit_counters.sh [benches...]
B=${0:A:h}/../..; RB=$B/research/real-callers/ruby-bench; OUT=${0:A:h}/out
export GEM_HOME=$B/opt/gems-8c579c076a GEM_PATH=$B/opt/gems-8c579c076a
export WARMUP_ITRS=${WARMUP_ITRS:-10} MIN_BENCH_ITRS=${MIN_BENCH_ITRS:-10} MIN_BENCH_TIME=0
export ZJIT_BENCH_STATS=send_fallback_send_megamorphic,dynamic_send_count
for bench in ${@:-lobsters railsbench shipit}; do
  for build in ruby-8c579c076a ruby-8c579c076a-zjitfix; do
    R=$B/opt/$build/bin
    f=$OUT/zjit-$bench-$build.txt
    (cd $RB/benchmarks/$bench && PATH=$R:$PATH OUT_CSV_PATH=$OUT/zjit-$bench-$build.csv \
      taskpolicy -b nice -n 19 $R/ruby --zjit --zjit-stats benchmark.rb) > $f 2>&1
    echo "$bench $build exit $? $(grep -c '^ *#' $f) iterations"
  done
done
