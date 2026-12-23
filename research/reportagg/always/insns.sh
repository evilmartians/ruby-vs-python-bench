#!/usr/bin/env bash
# Instructions retired per operation for bench/array_sum_count_insns2.rb:
# (insns at N2 - insns at N1) / (N2 - N1), from /usr/bin/time -l. Estimates, not timings.
# Usage: insns.sh LABEL RUBY > out/insns-LABEL.tsv   (all cases, interpreter/--yjit/--zjit)
set -u
L=$1; R=$2
D=$(cd "$(dirname "$0")/.." && pwd)
F=$D/bench/array_sum_count_insns2.rb
one() {
  local mode=$1 c=$2 n1 n2
  case $c in
    count_i1000|count_f1000) n1=100000; n2=3100000 ;;   # size-independent
    *block*1000) n1=2000; n2=22000 ;;
    *1000) n1=20000; n2=220000 ;;
    *) n1=100000; n2=3100000 ;;
  esac
  m() { taskpolicy -b nice -n 19 /usr/bin/time -l $R $mode $F $c $1 2>&1 >/dev/null | awk '/instructions retired/ {print $1}'; }
  local a b; a=$(m $n1); b=$(m $n2)
  printf '%s\t%s\t%s\t%d\n' "$L" "${mode:-interp}" "$c" $(( (b - a) / (n2 - n1) ))
}
export -f one; export R F L
for mode in "" --yjit --zjit; do
  for c in $($R $F); do echo "$mode|$c"; done
done | xargs -P4 -I{} bash -c 'IFS="|" read -r mode c <<< "{}"; one "$mode" "$c"'
