#!/bin/zsh
# count (patch 2), gsub part 1 (patch 4), and the no-GMP column for patch 5.
cd ${0:A:h}
O=../../opt; M=$O/ruby-master-fresh/bin/ruby; BR=/opt/homebrew/opt/ruby/bin/ruby
C=$O/ruby-master-count-alone/bin/ruby; G=$O/ruby-master-gsub-part1/bin/ruby; N=$O/ruby-master-nogmp/bin/ruby
for mode in "" "--yjit" "--zjit"; do
  tag=${mode:-interp}; tag=${tag#--}
  RUN_DURATION=1 $BR bdrun.rb out/time-count-$tag.md 5 "master::$M $mode" "patched::$C $mode" -- ../../src/ruby-count-alone/benchmark/array_count.yml ../real-callers/array_count_real_callers.yml
done
for mode in "" "--yjit" "--zjit"; do
  tag=${mode:-interp}; tag=${tag#--}
  RUN_DURATION=1 $BR bdrun.rb out/time-gsub1-$tag.md 5 "master::$M $mode" "patched::$G $mode" -- ../../src/ruby-gsub-part1/benchmark/string_gsub.yml ../real-callers/string_gsub_real_callers.yml
done
RUN_DURATION=1 $BR bdrun.rb out/time-bignum-divmod-3way.md 5 "master::$M" "patched::$O/ruby-master-gmpconv/bin/ruby" "nogmp::$N" -- ../../src/ruby-bignum-gmp/benchmark/bignum_gmp_divmod.yml
$BR bdrun.rb out/time-pidigits-3way.md 5 "master::$M" "patched::$O/ruby-master-gmpconv/bin/ruby" "nogmp::$N" -- ../../patches/ruby/5-bignum-gmp-limb-copy.pidigits.yml
