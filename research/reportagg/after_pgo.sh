#!/usr/bin/env bash
# Waits for chain.sh to finish the PGO+LTO build, then runs the correctness checks on it.
cd "$(dirname "$0")"
until grep -q "^pgo exit" chain.log 2>/dev/null; do sleep 60; done
B=$(cd ../.. && pwd)
R=$B/opt/ruby-master-proposed-pgo/bin/ruby
{ date; $R -v; } > out/checksums-pgo.txt 2>&1
taskpolicy -b nice -n 19 "$B/src/ruby-variants/check.sh" "$R" >> out/checksums-pgo.txt 2>&1; echo "check exit $?" >> out/checksums-pgo.txt
taskpolicy -b nice -n 19 "$R" --zjit verify/diff_iterators.rb > out/diff-pgo-zjit.txt 2>&1
diff -q out/diff-fresh.txt out/diff-pgo-zjit.txt >> out/checksums-pgo.txt 2>&1 && echo "diff_iterators --zjit identical to stock" >> out/checksums-pgo.txt
(cd build-pgo && taskpolicy -b nice -n 19 /opt/homebrew/opt/ruby/bin/ruby --disable=gems ../src/bootstraptest/runner.rb --ruby="./miniruby -I../src/lib -I. -I.ext/common -r./arm64-darwin25-fake" > ../out/btest-pgo.log 2>&1; echo "btest exit $?" >> ../out/checksums-pgo.txt)
