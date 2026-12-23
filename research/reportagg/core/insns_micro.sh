#!/usr/bin/env bash
# Instructions retired per operation for bench/array_sum_count_insns.rb, (insns at N2 - insns at N1)/(N2 - N1).
# Deterministic estimate, not a timing. Usage: insns_micro.sh RUBY "OPTS" CASE [N1 N2]
set -u
R=$1; O=$2; C=$3; N1=${4:-100000}; N2=${5:-1100000}
F=$(cd "$(dirname "$0")/.." && pwd)/bench/array_sum_count_insns.rb
m() { taskpolicy -b nice -n 19 /usr/bin/time -l $R $O $F $C $1 2>&1 >/dev/null | awk '/instructions retired/ {print $1}'; }
a=$(m $N1); b=$(m $N2)
echo "$C $(( (b - a) / (N2 - N1) ))"
