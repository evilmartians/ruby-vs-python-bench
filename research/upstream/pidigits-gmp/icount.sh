#!/usr/bin/env bash
# Instructions retired per division (macOS /usr/bin/time -l):
#   icount.sh RUBY XDIGITS YDIGITS ITERATIONS [op]
# Runs divcost.rb with ITERATIONS and with 0, three times each, and subtracts the minimums.
R=$1; X=$2; Y=$3; N=$4; OP=${5:-/}; D=$(cd "$(dirname "$0")" && pwd)
ic() { /usr/bin/time -l "$R" "$D/divcost.rb" "$X" "$Y" "$1" "$OP" 2>&1 >/dev/null | awk '/instructions retired/{print $1}'; }
a=$(for i in 1 2 3; do ic "$N"; done | sort -n | head -1)
b=$(for i in 1 2 3; do ic 0; done | sort -n | head -1)
echo $(( (a - b) / N ))
