#!/usr/bin/env bash
# Correctness only. Runs the Ruby tests the patches touch in the build tree of the given variant
# (default o3), in the interpreter and under each JIT, then btest. Calls the test runners directly
# (the commands `make test-all` / `make btest` run) so no make step races the other build that
# shares the source tree.
set -u
V=${1:-o3}
RD=$(cd "$(dirname "$0")" && pwd)   # copy of ../verify/run_tests.sh, run from core/
cd "$RD/build-$V"
LOG=$RD/out/tests-$V.log; : > "$LOG"
T="ruby/test_array.rb ruby/test_enum.rb ruby/test_enumerator.rb ruby/test_iterator.rb ruby/test_backtrace.rb ruby/test_yjit.rb ruby/test_zjit_cli.rb"
RUN="taskpolicy -b nice -n 19"
BASE="./miniruby -I../src/lib -I. -I.ext/common ../src/tool/runruby.rb --extout=.ext --"
export RUBY_TEST_TIMEOUT_SCALE=${RUBY_TEST_TIMEOUT_SCALE:-4}
for opts in "" "--yjit" "--zjit"; do
  echo "=== test-all RUN_OPTS='$opts'" >> "$LOG"
  (cd ../src/test && true)
  $RUN $BASE $opts -r../src/tool/lib/_tmpdir ../src/test/runner.rb --ruby="$BASE $opts" \
    --excludes-dir=../src/test/.excludes --name='!/memory_leak/' -j4 \
    $(for t in $T; do echo ../src/test/$t; done) >> "$LOG" 2>&1
  echo "exit $?" >> "$LOG"
done
for opts in "" "--zjit" "--yjit"; do
  echo "=== btest RUN_OPTS='$opts'" >> "$LOG"
  $RUN /opt/homebrew/opt/ruby/bin/ruby --disable=gems ../src/bootstraptest/runner.rb \
    --ruby="./miniruby -I../src/lib -I. -I.ext/common -r./arm64-darwin25-fake $opts" >> "$LOG" 2>&1
  echo "exit $?" >> "$LOG"
done
grep -E "^===|tests, .* assertions|^PASS|FAIL|^exit" "$LOG"
