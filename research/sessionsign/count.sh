#!/bin/sh
# Usage: count.sh LABEL BENCH INNER cmd... (cmd gets "BENCH 1 INNER" appended)
# Prints instructions retired per run() call: (I(INNER) - I(0)) / INNER, from
# /usr/bin/time -l, taking the lowest of 3 processes for each. Deterministic
# estimate only; runs on the efficiency cores (taskpolicy -b).
L=$1; B=$2; N=$3; shift 3
best() { m=""; for i in 1 2 3; do v=$(taskpolicy -b nice -n 19 /usr/bin/time -l "$@" 2>&1 >/dev/null | awk '/instructions retired/{print $1}'); [ -z "$m" ] || [ "$v" -lt "$m" ] && m=$v; done; echo $m; }
I0=$(best "$@" $B 1 0); IN=$(best "$@" $B 1 $N)
echo "$L $(( (IN - I0) / N ))"
