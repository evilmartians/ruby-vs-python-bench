#!/usr/bin/env bash
# PGO training run for the instrumented build (build-pgo-gen), then merge into pgo.profdata.
# The training set mirrors CPython's PGO set (Lib/test/libregrtest/pgo.py, run by
# `make profile-opt` as `-m test --pgo`): the interpreter's own regression tests for the core
# types and the C-backed standard library modules a typical program uses. CPython's list maps
# onto Ruby's tests as noted on each line. Nothing from web/, benchmarksgame/ or awfy/ runs here.
set -u
# Same list as src/ruby-variants/train.sh. test_array.rb is master's copy (train-tests/), so the
# tests the patches add do not shape the profile.
VD=$(cd "$(dirname "$0")" && pwd)   # copy of ../train.sh, run from core/
BUILD=$VD/build-pgo-gen
OUT=$VD/train-prof
rm -rf "$OUT"; mkdir -p "$OUT"
TESTS=(
  /Users/irinanazarova/Projects/ruby-vs-python-bench/research/reportagg/train-tests/test_array.rb ruby/test_hash.rb ruby/test_set.rb        # test_array, test_collections, test_set, test_ordered_dict
  ruby/test_string.rb ruby/test_m17n.rb ruby/test_transcode.rb # test_str, test_bytes, test_codecs
  ruby/test_regexp.rb                                          # test_re
  ruby/test_integer.rb ruby/test_bignum.rb ruby/test_float.rb  # test_int, test_long, test_float, test_binop
  ruby/test_complex.rb ruby/test_rational.rb ruby/test_math.rb # test_complex, test_cmath, test_math, test_decimal
  ruby/test_pack.rb                                            # test_struct, test_binascii, test_base64
  ruby/test_struct.rb ruby/test_data.rb                        # test_dataclasses
  ruby/test_proc.rb ruby/test_method.rb                        # test_functools, test_operator
  ruby/test_enum.rb ruby/test_enumerator.rb ruby/test_lazy_enumerator.rb  # test_itertools
  ruby/test_fiber.rb                                           # test_generators
  ruby/test_pattern_matching.rb                                # test_patma
  ruby/test_marshal.rb                                         # test_pickle
  ruby/test_sprintf.rb                                         # test_fstring
  ruby/test_time.rb ruby/test_time_tz.rb date                  # test_time, test_datetime
  json                                                         # test_json
  digest openssl/test_digest.rb openssl/test_hmac.rb           # test_hashlib
  test_pp.rb stringio strscan zlib                             # test_pprint, test_memoryview, test_bz2/test_lzma
)
cd "$BUILD"
export LLVM_PROFILE_FILE=$OUT/%p.profraw   # one file per process: online merging (%m) raced and dropped profiles
taskpolicy -b nice -n 19 make test-all TESTS="${TESTS[*]}" TESTOPTS="-j4" > "$VD/train.log" 2>&1
echo "test-all exit $?" | tee -a "$VD/train.log"
taskpolicy -b nice -n 19 xcrun llvm-profdata merge -o "$VD/pgo.profdata" "$OUT"/*.profraw && ls -la "$VD/pgo.profdata"
rm -rf "$OUT"   # 1.6 GB of raw profiles once merged
