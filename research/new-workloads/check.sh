#!/bin/sh
# Correctness only: runs every draft workload twice (one iteration, inner 1) on each
# interpreter and prints the checksums side by side. No timing is reported.
# Usage: research/new-workloads/check.sh [Name ...]
cd "$(dirname "$0")" || exit 1
ROOT=../..
RUBY=$ROOT/opt/ruby-master/bin/ruby
PY=$ROOT/opt/python-main/bin/python3
NAMES=${*:-"Serializer QueryBuilder Policy Checkout ComponentRender FormValidate CsvImport TreeRouter WebhookIngest"}
status=0
for n in $NAMES; do
  a=$($RUBY ruby/harness.rb "$n" 2 1 | sed -n 's/.*checksum=//p')
  b=$($RUBY --yjit ruby/harness.rb "$n" 2 1 | sed -n 's/.*checksum=//p')
  c=$($RUBY --zjit ruby/harness.rb "$n" 2 1 | sed -n 's/.*checksum=//p')
  d=$(/opt/homebrew/opt/ruby/bin/ruby --yjit ruby/harness.rb "$n" 2 1 | sed -n 's/.*checksum=//p')
  e=$(PYTHON_JIT=0 $PY python/harness.py "$n" 2 1 | sed -n 's/.*checksum=//p')
  f=$(PYTHON_JIT=1 $PY python/harness.py "$n" 2 1 | sed -n 's/.*checksum=//p')
  if [ -n "$a" ] && [ "$a" = "$b" ] && [ "$a" = "$c" ] && [ "$a" = "$d" ] && [ "$a" = "$e" ] && [ "$a" = "$f" ]; then
    echo "OK    $n $a"
  else
    echo "DIFF  $n ruby=$a yjit=$b zjit=$c ruby4.0.5=$d py=$e pyjit=$f"; status=1
  fi
done
exit $status
