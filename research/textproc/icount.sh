#!/usr/bin/env bash
# Deterministic estimate: instructions retired per TextProcessing run (or another workload),
# from /usr/bin/time -l, as (I(inner=K) - I(inner=0)) / K. Not a timing.
# Usage: icount.sh <label> <K> <cmd...>   (cmd gets "<script> NAME 1 inner" appended by caller form below)
#   icount.sh ruby 30 opt/ruby-master-fresh/bin/ruby [-r variant.rb] -- web/ruby/harness.rb TextProcessing
set -eu
label=$1; K=$2; shift 2
cmd=(); while [ "$1" != "--" ]; do cmd+=("$1"); shift; done; shift
script=$1; name=$2
ins() { taskpolicy -b nice -n 19 /usr/bin/time -l "${cmd[@]}" "$script" "$name" 1 "$1" 2>&1 >/dev/null | awk '/instructions retired/{print $1}'; }
chk=$(taskpolicy -b nice -n 19 "${cmd[@]}" "$script" "$name" 1 1 | tail -1)
i0=$(ins 0); iK=$(ins "$K")
echo "$label $chk per_run_instructions=$(( (iK - i0) / K ))"
