#!/bin/zsh
# Bignum (patch 5) and openssl HMAC timing, interpreter only.
cd ${0:A:h}
O=../../opt; M=$O/ruby-master-fresh/bin/ruby; G=$O/ruby-master-gmpconv/bin/ruby
BR=/opt/homebrew/opt/ruby/bin/ruby
RUN_DURATION=1 $BR bdrun.rb out/time-bignum-divmod.md 5 "master::$M" "patched::$G" -- ../../src/ruby-bignum-gmp/benchmark/bignum_gmp_divmod.yml
$BR bdrun.rb out/time-pidigits.md 5 "master::$M" "patched::$G" -- ../../patches/ruby/5-bignum-gmp-limb-copy.pidigits.yml
S=../sessionsign
RUN_DURATION=1 $BR bdrun.rb out/time-hmac-ossl365.md 5 "master::$M -I$S/openssl-gem-master/lib -I$S/build/base" "patched::$M -I$S/openssl-gem/lib -I$S/build/patched" -- ../../patches/openssl-gem/1-hmac-oneshot.bench.yml
RUN_DURATION=1 $BR bdrun.rb out/time-hmac-libressl.md 5 "master::$M -I$S/openssl-gem-master/lib -I$S/build/base-libressl" "patched::$M -I$S/openssl-gem/lib -I$S/build/patched-libressl" -- ../../patches/openssl-gem/1-hmac-oneshot.bench.yml
