#!/bin/zsh
# ruby-bench railsbench, master 8b26712bad -O3 vs + patch 2 (count) -O3, interpreter/YJIT/ZJIT.
# Not ruby-bench's run_benchmarks.rb --headline: the benchmark run directly with its default
# harness, 10 warm-up + 20 measured iterations per process, 3 processes per build and mode,
# builds alternated, each process after the quiet gate. Reports the mean of the measured iterations.
B=${0:A:h}/../..; RB=$B/research/real-callers/ruby-bench; OUT=${0:A:h}/out/headline-count
export GEM_HOME=$B/opt/gems-8b26712bad GEM_PATH=$B/opt/gems-8b26712bad
export WARMUP_ITRS=10 MIN_BENCH_ITRS=20 MIN_BENCH_TIME=0
quiet() { n=0; while [ $n -lt 3 ]; do l=$(sysctl -n vm.loadavg | awk '{print $2}');
  if awk -v l="$l" 'BEGIN{exit !(l<3)}'; then n=$((n+1)); else n=0; fi; sleep 30; done; uptime; }
mkdir -p $OUT
# install gems once with the stock build
(cd $RB/benchmarks/railsbench && PATH=$B/opt/ruby-master-fresh/bin:$PATH MIN_BENCH_ITRS=1 WARMUP_ITRS=0 \
  $B/opt/ruby-master-fresh/bin/ruby benchmark.rb > $OUT/setup.txt 2>&1)
for round in 1 2 3; do
  for mode in "" "--yjit" "--zjit"; do
    for build in ruby-master-fresh ruby-master-count-alone; do
      u=$(quiet)
      tag=${mode:-interp}; f=$OUT/railsbench-$build-${tag#--}-$round.txt
      (cd $RB/benchmarks/railsbench && PATH=$B/opt/$build/bin:$PATH OUT_CSV_PATH=$OUT/x.csv \
        $B/opt/$build/bin/ruby ${=mode} benchmark.rb) > $f 2>&1
      echo "$u | $build $tag round $round: $(grep 'Average of last' $f)"
    done
  done
done
