#!/usr/bin/env bash
# Same as insns.sh for the given cases only. Usage: insns_cases.sh LABEL RUBY CASE...
set -u
L=$1; R=$2; shift 2
D=$(cd "$(dirname "$0")" && pwd)
eval "$(sed -n "/^one()/,/^}/p" $D/insns.sh)"
F=$D/../bench/array_sum_count_insns2.rb
for mode in "" --yjit --zjit; do for c in "$@"; do one "$mode" "$c"; done; done
