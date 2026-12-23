#!/bin/zsh
# Patch 1 timing: master 8b26712bad -O3 vs master + patch 1 alone -O3, three modes.
cd ${0:A:h}
O=../../opt; M=$O/ruby-master-fresh/bin/ruby; P=$O/ruby-master-p1-arycmp/bin/ruby
Y="../../src/ruby-p1-alone/benchmark/array_cmp.yml ../real-callers/array_cmp_real_callers.yml"
for mode in "" "--yjit" "--zjit"; do
  tag=${mode:-interp}; tag=${tag#--}
  RUN_DURATION=1 /opt/homebrew/opt/ruby/bin/ruby bdrun.rb out/time-p1-$tag.md 5 "master::$M $mode" "patched::$P $mode" -- ${=Y}
done
