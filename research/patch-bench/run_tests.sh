#!/usr/bin/env bash
# Correctness only. Runs the given test files in a build tree under the interpreter, --yjit and
# --zjit (the commands `make test-all` runs), then btest in the same three modes unless NOBTEST=1.
# Usage: run_tests.sh <build dir> <source dir> <log> test/ruby/test_x.rb ...
set -u
BUILD=$(cd "$1" && pwd); SRC=$(cd "$2" && pwd); LOG=$(cd "$(dirname "$3")" && pwd)/$(basename "$3"); shift 3
: > "$LOG"
cd "$BUILD"
RUN="taskpolicy -b nice -n 19"
BASE="./miniruby -I$SRC/lib -I. -I.ext/common $SRC/tool/runruby.rb --extout=.ext --"
export RUBY_TEST_TIMEOUT_SCALE=${RUBY_TEST_TIMEOUT_SCALE:-4}
for opts in "" "--yjit" "--zjit"; do
  echo "=== test-all RUN_OPTS='$opts'" >> "$LOG"
  $RUN $BASE $opts -r$SRC/tool/lib/_tmpdir $SRC/test/runner.rb --ruby="$BASE $opts" \
    --excludes-dir=$SRC/test/.excludes --name='!/memory_leak/' -j4 \
    $(for t in "$@"; do echo $SRC/$t; done) >> "$LOG" 2>&1
  echo "exit $?" >> "$LOG"
done
if [ "${NOBTEST:-0}" != 1 ]; then
  for opts in "" "--yjit" "--zjit"; do
    echo "=== btest RUN_OPTS='$opts'" >> "$LOG"
    $RUN /opt/homebrew/opt/ruby/bin/ruby --disable=gems $SRC/bootstraptest/runner.rb \
      --ruby="./miniruby -I$SRC/lib -I. -I.ext/common -r./arm64-darwin25-fake $opts" >> "$LOG" 2>&1
    echo "exit $?" >> "$LOG"
  done
fi
grep -E "^===|tests, .* assertions|^PASS|FAIL|^exit" "$LOG"
