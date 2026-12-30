#!/usr/bin/env bash
# PGO on Linux x86-64 with GCC, on a Fly.io performance-8x machine (8 dedicated vCPUs).
# Same Ruby commit (master 8b26712bad), same training list (src/ruby-variants/train.sh) and same
# ruby-bench commit and method as research/patch-bench/headline_pgo.sh on the Mac.
# Runs inside the machine (image ruby:4.0-trixie, volume at /data). Usage:
#   vm.sh setup | build <o3|lazy|lto|pgo-gen|pgo|pgo-lto> | train | bench-setup | run [rounds] | all [rounds]
set -u
# RUN=<name> keeps a second Ruby (RUBY_SHA=...) in /data/<name>, with its own builds, gems and results.
D=/data; W=$D${RUN:+/$RUN}; SRC=$W/ruby; RB=$D/ruby-bench; OPT=$W/opt; OUT=$W/out; GEMS=$W/gems
RUBY_SHA=${RUBY_SHA:-8b26712bad17680fde5ae49de52b2478cc22f918}  # v4.1.0 is 149c31e378308005379fb8ccaf649426ebb7a5e1
RB_SHA=ad736c2140ac3baa10b7fab4ed18f760f27a47d9
mkdir -p $OPT $OUT
log() { echo "$(date '+%F %T') $*" | tee -a $OUT/progress.txt; }

setup() {
  apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq rustc cargo libyaml-dev \
    libffi-dev libgmp-dev libssl-dev zlib1g-dev libreadline-dev libsqlite3-dev procps time > $OUT/apt.log 2>&1
  [ -d $SRC ] || { git init -q $SRC && git -C $SRC fetch -q --depth 1 https://github.com/ruby/ruby.git $RUBY_SHA \
    && git -C $SRC checkout -q FETCH_HEAD && (cd $SRC && ./autogen.sh > /dev/null); }
  [ -d $RB ] || { git init -q $RB && git -C $RB fetch -q --depth 1 https://github.com/ruby/ruby-bench.git $RB_SHA \
    && git -C $RB checkout -q FETCH_HEAD; }
  { uname -a; nproc; grep -m1 'model name' /proc/cpuinfo; gcc --version | head -1; rustc --version; ruby -v;
    git -C $SRC rev-parse HEAD; git -C $RB rev-parse HEAD; } > $OUT/versions.txt
  log "setup done"; cat $OUT/versions.txt
}

# The PGO builds share one build directory: GCC finds each object's profile (.gcda) next to it.
# -fno-reorder-blocks-and-partition: with a profile, GCC splits functions into .text.hot and
# .text.unlikely, and vm.c's computed-goto label table then fails to assemble ("can't resolve
# .text.hot - .L46").
build() {
  local v=$1; local b=$W/b-$1 cc=gcc extra=""
  case $v in
    o3)      ;;
    lazy)    extra="cppflags=-DUSE_LAZY_LOAD=1" ;;   # -O3 plus lazy ISeq loading from binary (off by default in vm_core.h)
    lto)     cc="gcc -flto=auto -ffat-lto-objects" ;;   # the form of Ruby's GCC LTO CI job
    pgo-gen) b=$W/b-pgo; cc="gcc -fprofile-generate -fprofile-update=atomic" ;;
    pgo)     b=$W/b-pgo; cc="gcc -fprofile-use -fprofile-correction -Wno-missing-profile -fno-reorder-blocks-and-partition" ;;
    pgo-lto) b=$W/b-pgo; cc="gcc -flto=auto -ffat-lto-objects -fprofile-use -fprofile-correction -Wno-missing-profile -fno-reorder-blocks-and-partition" ;;
    *) echo "unknown variant $v"; return 2 ;;
  esac
  if [ "$b" = $W/b-pgo ] && [ "$v" != pgo-gen ]; then
    # keep the training profiles, drop everything compiled
    (cd $b && find . -name '*.o' -delete -o -name '*.so' -delete -o -name '*.a' -delete && rm -f miniruby ruby)
  else
    rm -rf $b
  fi
  mkdir -p $b && cd $b
  $SRC/configure --prefix=$OPT/$v --enable-yjit --enable-zjit --disable-install-doc \
    --with-gcc="$cc" ${extra:+"$extra"} > configure-$v.log 2>&1 || { log "configure $v FAILED"; return 1; }
  make -j8 > make-$v.log 2>&1 || { log "make $v FAILED"; return 1; }
  make install > install-$v.log 2>&1 || { log "install $v FAILED"; return 1; }
  log "built $v: $($OPT/$v/bin/ruby -v)"
}

TESTS="ruby/test_array.rb ruby/test_hash.rb ruby/test_set.rb ruby/test_string.rb ruby/test_m17n.rb
  ruby/test_transcode.rb ruby/test_regexp.rb ruby/test_integer.rb ruby/test_bignum.rb ruby/test_float.rb
  ruby/test_complex.rb ruby/test_rational.rb ruby/test_math.rb ruby/test_pack.rb ruby/test_struct.rb
  ruby/test_data.rb ruby/test_proc.rb ruby/test_method.rb ruby/test_enum.rb ruby/test_enumerator.rb
  ruby/test_lazy_enumerator.rb ruby/test_fiber.rb ruby/test_pattern_matching.rb ruby/test_marshal.rb
  ruby/test_sprintf.rb ruby/test_time.rb ruby/test_time_tz.rb date json digest openssl/test_digest.rb
  openssl/test_hmac.rb test_pp.rb stringio strscan zlib"

train() {
  cd $W/b-pgo
  find . -name '*.gcda' -delete   # profiles written by miniruby during the build are not training data
  make test-all TESTS="$(echo $TESTS)" TESTOPTS="-j4" > $OUT/train.log 2>&1
  log "train: $(tail -3 $OUT/train.log | grep -E 'tests,' ) ; gcda files: $(find . -name '*.gcda' | wc -l)"
}

quiet() { while awk '{exit !($1 >= 1.5)}' /proc/loadavg; do sleep 20; done; cat /proc/loadavg; }

runone() { # bench build mode outfile
  local flag=""; [ $3 = yjit ] && flag=--yjit; [ $3 = zjit ] && flag=--zjit
  (cd $RB/benchmarks/$1 && GEM_HOME=$GEMS GEM_PATH=$GEMS PATH=$OPT/$2/bin:$PATH OUT_CSV_PATH=$4.csv \
    $OPT/$2/bin/ruby $flag benchmark.rb) > $4 2>&1
}

BENCHES="railsbench lobsters erubi-rails shipit activerecord"
BUILDS="o3 lto pgo pgo-lto"

bench_setup() {
  export WARMUP_ITRS=0 MIN_BENCH_ITRS=1 MIN_BENCH_TIME=0
  for b in $BENCHES; do for v in $BUILDS; do
    runone $b $v interp $OUT/setup-$b-$v.txt
    log "setup $b $v: $(grep -c 'itr #' $OUT/setup-$b-$v.txt) itr, $(tail -1 $OUT/setup-$b-$v.txt | cut -c1-80)"
  done; done
}

run() {
  export WARMUP_ITRS=10 MIN_BENCH_ITRS=20 MIN_BENCH_TIME=0
  log "run start"
  for round in $(seq 1 ${1:-3}); do
    order=($BUILDS); [ $((round % 2)) = 0 ] && order=(pgo-lto pgo lto o3)
    for b in $BENCHES; do for mode in interp yjit zjit; do for v in ${order[@]}; do
      f=$OUT/pgo-$b-$v-$mode-$round.txt
      [ -f $f ] && grep -q 'Average of last' $f && continue
      l=$(quiet); runone $b $v $mode $f
      log "load $l | $b $v $mode r$round: $(grep 'Average of last' $f || echo FAILED)"
    done; done; done
  done
  log "run done"
}

case ${1:-} in
  setup) setup ;; build) build $2 ;; train) train ;; bench-setup) bench_setup ;; run) run ${2:-3} ;;
  all) setup && build o3 && build lto && build pgo-gen && train && build pgo && build pgo-lto && bench_setup && run ${2:-3} ;;
  *) sed -n 2,7p $0 ;;
esac
