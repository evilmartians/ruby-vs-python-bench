#!/usr/bin/env bash
# Instructions per operation for multiply, to_s and pow, default conversion vs RB_GMPCONV_FAST=1.
M=$1; D=$(cd "$(dirname "$0")" && pwd)
ic() { /usr/bin/time -l env $1 "$M" "$D/opcost.rb" $2 $3 $4 2>&1 >/dev/null | awk '/instructions retired/{print $1}'; }
printf "%-18s%14s%14s\n" "op digits n" "import/export" "limb copy"
for c in "mul 300 20000" "mul 1000 5000" "mul 20000 100" "mul 200000 5" "to_s 1000 5000" "to_s 20000 50" "pow 1000 200"; do
  set -- $c; printf "%-18s" "$c"
  for e in X=0 RB_GMPCONV_FAST=1; do a=$(ic $e $1 $2 $3); b=$(ic $e $1 $2 0); printf "%14d" $(( (a-b)/$3 )); done; echo
done
