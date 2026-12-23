#!/usr/bin/env bash
# Correctness, not timing: each web workload for N iterations (default 30, so the JITs compile
# the hot code) under interpreter, --yjit and --zjit, checksum against the known values.
# Usage: check_warm.sh /path/to/bin/ruby [N]
set -u
R=$1; N=${2:-30}
B=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$B/web/ruby"
fail=0
while read -r w want; do
  for mode in "" --yjit --zjit; do
    got=$(taskpolicy -b nice -n 19 "$R" $mode harness.rb "$w" "$N" 1 2>&1 | sed -n 's/.*checksum=//p')
    if [ "$got" = "$want" ]; then s=ok; else s=FAIL; fail=1; fi
    printf '%-16s %-7s %s (%s)\n' "$w" "${mode:-interp}" "$s" "$got"
  done
done <<'LIST'
JsonApi 26697224
HtmlRender 46331
Router 3339975284
RequestParse 3910933858
OrmHydrate 934668398
ReportAggregate 855153012
TextProcessing 123286811
SessionSign 3114018251
LIST
exit $fail
