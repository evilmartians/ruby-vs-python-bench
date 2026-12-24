#!/bin/zsh
# ruby-bench headline-style timings for the three open placeholders:
#   patch 2 (count)       erubi-rails lobsters shipit            8b26712bad vs + count-alone      interp/YJIT/ZJIT
#   patch 4 (gsub part 1) hexapdf railsbench mail lobsters liquid-render sequel
#                                                                8b26712bad vs + gsub-part1        interp/YJIT/ZJIT
#   patch 3 (zjit)        lobsters railsbench shipit             8c579c076a vs + zjitfix           ZJIT
# Same method as headline_count.sh: each benchmark's own harness, 10 warm-up + 20 measured
# iterations per process, builds alternated, quiet gate (1-min load < 3 on 3 checks 20 s apart)
# before each process. Rounds are the outer loop, so a stopped run still has whole rounds.
# Usage: headline_rest.sh setup   (install gems, one iteration per benchmark and gem set)
#        headline_rest.sh run [rounds]
B=${0:A:h}/../..; RB=$B/research/real-callers/ruby-bench; OUT=${0:A:h}/out/headline-rest
mkdir -p $OUT
quiet() { n=0; while [ $n -lt 3 ]; do l=$(sysctl -n vm.loadavg | awk '{print $2}');
  if awk -v l="$l" 'BEGIN{exit !(l<3)}'; then n=$((n+1)); else n=0; fi; sleep 20; done; uptime; }

# one job per line: patch base_gems bench build_a build_b modes
JOBS=(
  "p4 8b26712bad hexapdf       ruby-master-fresh ruby-master-gsub-part1 interp,yjit,zjit"
  "p4 8b26712bad railsbench    ruby-master-fresh ruby-master-gsub-part1 interp,yjit,zjit"
  "p4 8b26712bad mail          ruby-master-fresh ruby-master-gsub-part1 interp,yjit,zjit"
  "p4 8b26712bad lobsters      ruby-master-fresh ruby-master-gsub-part1 interp,yjit,zjit"
  "p4 8b26712bad liquid-render ruby-master-fresh ruby-master-gsub-part1 interp,yjit,zjit"
  "p4 8b26712bad sequel        ruby-master-fresh ruby-master-gsub-part1 interp,yjit,zjit"
  "p2 8b26712bad erubi-rails   ruby-master-fresh ruby-master-count-alone interp,yjit,zjit"
  "p2 8b26712bad lobsters      ruby-master-fresh ruby-master-count-alone interp,yjit,zjit"
  "p2 8b26712bad shipit        ruby-master-fresh ruby-master-count-alone interp,yjit,zjit"
  "p3 8c579c076a lobsters      ruby-8c579c076a ruby-8c579c076a-zjitfix zjit"
  "p3 8c579c076a railsbench    ruby-8c579c076a ruby-8c579c076a-zjitfix zjit"
  "p3 8c579c076a shipit        ruby-8c579c076a ruby-8c579c076a-zjitfix zjit"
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
    for build in $4 $5; do f=$OUT/setup-$3-$build.txt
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
  for j in $JOBS; do set -- ${=j}; p=$1 gems=$2 bench=$3 a=$4 b=$5
    for mode in ${(s:,:)6}; do
      for build in $a $b; do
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
