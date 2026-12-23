#!/bin/sh
# Usage: count_band.sh LABEL BENCH INNER cmd... (cmd gets "BENCH 1 INNER" appended)
# Like count.sh, but prints the min and max over 3 paired processes of
# (I(INNER) - I(0)) / INNER, instructions retired from /usr/bin/time -l.
# Deterministic estimate only; runs on the efficiency cores (taskpolicy -b).
L=$1; B=$2; N=$3; shift 3
one() { taskpolicy -b nice -n 19 /usr/bin/time -l "$@" 2>&1 >/dev/null | awk '/instructions retired/{print $1}'; }
vals=""
for i in 1 2 3; do
  a=$(one "$@" $B 1 0); b=$(one "$@" $B 1 $N)
  vals="$vals $(( (b - a) / N ))"
done
echo "$L $(echo $vals | tr ' ' '\n' | sort -n | head -1) $(echo $vals | tr ' ' '\n' | sort -n | tail -1)  [$vals ]"
