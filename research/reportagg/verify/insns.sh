#!/usr/bin/env bash
# Deterministic estimate, not a timing: instructions retired per ReportAggregate iteration in
# steady state, from /usr/bin/time -l, as (insns at N2 iterations - insns at N1) / (N2 - N1).
# Runs on the efficiency cores. Usage: insns.sh LABEL CMD... (CMD runs harness.rb from web/ruby)
set -u
label=$1; shift
B=$(cd "$(dirname "$0")/../../.." && pwd)
N1=${N1:-20}; N2=${N2:-220}; W=${W:-ReportAggregate}
run() { (cd "$B/web/ruby" && taskpolicy -b nice -n 19 /usr/bin/time -l "$@" harness.rb $W $1_N 1 2>&1 >/dev/null | awk '/instructions retired/ {print $1}'); }
i1=$(cd "$B/web/ruby" && taskpolicy -b nice -n 19 /usr/bin/time -l "$@" harness.rb $W $N1 1 2>&1 >/dev/null | awk '/instructions retired/ {print $1}')
i2=$(cd "$B/web/ruby" && taskpolicy -b nice -n 19 /usr/bin/time -l "$@" harness.rb $W $N2 1 2>&1 >/dev/null | awk '/instructions retired/ {print $1}')
echo "$label $W insns/iter=$(( (i2 - i1) / (N2 - N1) )) (N1=$N1:$i1 N2=$N2:$i2)"
