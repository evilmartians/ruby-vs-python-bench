#!/bin/zsh
# Rerun of array_count.yml after removing its fixed loop_count (2000 iterations measured mostly
# JIT compile time and process noise).
cd ${0:A:h}
O=../../opt; M=$O/ruby-master-fresh/bin/ruby; C=$O/ruby-master-count-alone/bin/ruby
for mode in "" "--yjit" "--zjit"; do
  tag=${mode:-interp}; tag=${tag#--}
  RUN_DURATION=1 /opt/homebrew/opt/ruby/bin/ruby bdrun.rb out/time-count2-$tag.md 5 "master::$M $mode" "patched::$C $mode" -- ../../src/ruby-count-alone/benchmark/array_count.yml
done
