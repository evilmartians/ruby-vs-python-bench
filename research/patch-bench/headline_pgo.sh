#!/bin/zsh
# Does a PGO+LTO Ruby run Rails faster? ruby-bench's Rails and web benchmarks on three builds of the
# same commit (master 8b26712bad): ruby-master-fresh (default -O3), ruby-master-lto (ThinLTO only)
# and ruby-master-pgo (PGO+ThinLTO, trained on 5,213 test-all tests chosen like CPython's PGO set; train.sh).
# Same method as headline_rest.sh: each benchmark's own harness, 10 warm-up + 20 measured
# iterations per process, builds alternated within each mode, their order reversed on even rounds. Quiet gate: 1-min load < 4.5 on 3
# checks 20 s apart (the machine's idle load was 3.5 to 4 on December 25; uptime is recorded).
# Usage: headline_pgo.sh setup | headline_pgo.sh run [rounds]
B=${0:A:h}/../..; RB=$B/research/real-callers/ruby-bench; OUT=${0:A:h}/out/headline-pgo
mkdir -p $OUT
quiet() { n=0; while [ $n -lt 3 ]; do l=$(sysctl -n vm.loadavg | awk '{print $2}');
  if awk -v l="$l" 'BEGIN{exit !(l<4.5)}'; then n=$((n+1)); else n=0; fi; sleep 20; done; uptime; }

# one job per line: patch base_gems bench build_a build_b modes
JOBS=(
  "pgo 8b26712bad railsbench   ruby-master-fresh ruby-master-lto ruby-master-pgo interp,yjit,zjit"
  "pgo 8b26712bad lobsters     ruby-master-fresh ruby-master-lto ruby-master-pgo interp,yjit,zjit"
  "pgo 8b26712bad erubi-rails  ruby-master-fresh ruby-master-lto ruby-master-pgo interp,yjit,zjit"
  "pgo 8b26712bad shipit       ruby-master-fresh ruby-master-lto ruby-master-pgo interp,yjit,zjit"
  "pgo 8b26712bad activerecord ruby-master-fresh ruby-master-lto ruby-master-pgo interp,yjit,zjit"
)

runone() { # gems bench build mode outfile [extra env]
  local gems=$1 bench=$2 build=$3 mode=$4 f=$5; local flag=""
  [ $mode = yjit ] && flag=--yjit; [ $mode = zjit ] && flag=--zjit
  (cd $RB/benchmarks/$bench && GEM_HOME=$B/opt/gems-$gems GEM_PATH=$B/opt/gems-$gems \
    PATH=$B/opt/$build/bin:$PATH OUT_CSV_PATH=$f.csv \
    $B/opt/$build/bin/ruby ${=flag} benchmark.rb) > $f 2>&1
}

if [ "$1" = setup ]; then
  export WARMUP_ITRS=0 MIN_BENCH_ITRS=1 MIN_BENCH_TIME=0
  for j in $JOBS; do set -- ${=j}
    for build in $4 $5 $6; do f=$OUT/setup-$3-$build.txt
      [ -f $f ] && grep -q 'Average of last' $f && continue
      runone $2 $3 $build interp $f
      echo "setup $3 $build: $(grep -c 'itr #' $f) itr, $(tail -1 $f | cut -c1-100)"
    done
  done
  exit 0
fi

export WARMUP_ITRS=10 MIN_BENCH_ITRS=20 MIN_BENCH_TIME=0
ROUNDS=${2:-3}
echo "start $(date)" >> $OUT/progress.txt
for round in $(seq 1 $ROUNDS); do
  for j in $JOBS; do set -- ${=j}; p=$1 gems=$2 bench=$3
    order=($4 $5 $6); [ $((round % 2)) = 0 ] && order=($6 $5 $4)
    for mode in ${(s:,:)7}; do
      for build in $order; do
        f=$OUT/$p-$bench-$build-$mode-$round.txt
        [ -f $f ] && grep -q 'Average of last' $f && continue
        u=$(quiet)
        runone $gems $bench $build $mode $f
        echo "$u | $p $bench $build $mode r$round: $(grep 'Average of last' $f || echo FAILED)" >> $OUT/progress.txt
      done
    done
  done
done
echo "done $(date)" >> $OUT/progress.txt
