#!/usr/bin/env bash
# Correctness only. Runs the Ruby tests the patches touch in the build tree of the given variant
# (default o3), in the interpreter and under each JIT, then btest. Calls the test runners directly
# (the commands `make test-all` / `make btest` run) so no make step races the other build that
# shares the source tree.
set -u
V=${1:-b}
RD=$(cd "$(dirname "$0")" && pwd)   # copy of ../verify/run_tests.sh, run from core/
SRC=src; [ "$V" = b ] && SRC=src-b; [ "$V" = c ] && SRC=src-c
cd "$RD/build-$V"
LOG=$RD/out/tests-$V.log; : > "$LOG"
T="ruby/test_array.rb ruby/test_enum.rb ruby/test_enumerator.rb ruby/test_iterator.rb ruby/test_backtrace.rb ruby/test_yjit.rb ruby/test_zjit_cli.rb ruby/test_module.rb ruby/test_autoload.rb ruby/test_eval.rb ruby/test_exception.rb ruby/test_rubyoptions.rb ruby/test_dir.rb ruby/test_const.rb ruby/test_method.rb ruby/test_settracefunc.rb"
RUN="taskpolicy -b nice -n 19"
BASE="./miniruby -I../$SRC/lib -I. -I.ext/common ../$SRC/tool/runruby.rb --extout=.ext --"
export RUBY_TEST_TIMEOUT_SCALE=${RUBY_TEST_TIMEOUT_SCALE:-4}
for opts in "" "--yjit" "--zjit"; do
  echo "=== test-all RUN_OPTS='$opts'" >> "$LOG"
  (cd ../$SRC/test && true)
  $RUN $BASE $opts -r../$SRC/tool/lib/_tmpdir ../$SRC/test/runner.rb --ruby="$BASE $opts" \
    --excludes-dir=../$SRC/test/.excludes --name='!/memory_leak/' -j4 \
    $(for t in $T; do echo ../$SRC/test/$t; done) >> "$LOG" 2>&1
  echo "exit $?" >> "$LOG"
done
for opts in "" "--zjit" "--yjit"; do
  echo "=== btest RUN_OPTS='$opts'" >> "$LOG"
  $RUN /opt/homebrew/opt/ruby/bin/ruby --disable=gems ../$SRC/bootstraptest/runner.rb \
    --ruby="./miniruby -I../$SRC/lib -I. -I.ext/common -r./arm64-darwin25-fake $opts" >> "$LOG" 2>&1
  echo "exit $?" >> "$LOG"
done
grep -E "^===|tests, .* assertions|^PASS|FAIL|^exit" "$LOG"
