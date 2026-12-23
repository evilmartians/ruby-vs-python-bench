#!/bin/sh
# Router counters and instructions retired for one build.
# Usage: router_counters.sh unpatched|patched [VARIANT]   (VARIANT: a file in web/ruby/variants, or "base")
set -u
V=$1; VAR=${2:-base}
ROOT=$HOME/Projects/ruby-vs-python-bench
B=$ROOT/src/ruby-zjit-receiver-type-build-rel/run-$V-stub
P=$ROOT/research/jit/jit_prelude.rb
O=$ROOT/research/upstream/zjit-receiver-type/out
cd $ROOT/web/ruby
REQ=""; [ "$VAR" != base ] && REQ="-r./variants/$VAR.rb"
run() {
  tag=$1; shift
  f=$O/router-$VAR-$V-$tag
  taskpolicy -b nice -n 19 /usr/bin/time -l $B --zjit "$@" --zjit-stats=$f.stats $REQ harness.rb Router 10 > $f.out 2> $f.time
  printf '%-14s %s insns=%s dyn=%s mega=%s exits=%s exc=%s\n' "$tag" "$(tail -1 $f.out)" \
    "$(awk '/instructions retired/{print $1}' $f.time)" \
    "$(awk '$1=="dynamic_send_count:"{print $2}' $f.stats)" \
    "$(awk '$1=="send_megamorphic:"{print $2}' $f.stats)" \
    "$(awk '$1=="side_exit_count:"{print $2}' $f.stats)" \
    "$(awk '$1=="exception_handler:"{print $2}' $f.stats)"
}
run default
run it200 --zjit-inline-threshold=200
run prelude -r$P
run prelude_it200 --zjit-inline-threshold=200 -r$P
