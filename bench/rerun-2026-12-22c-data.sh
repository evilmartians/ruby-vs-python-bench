#!/bin/zsh
# ReportAggregate with record types on both sides: Ruby Data.define vs Python slots dataclass,
# plus the top-N variants, on stock PGO and both patched builds. Starts after rerun-b finishes.
set -u
cd ~/Projects/ruby-vs-python-bench
L=logs/candidates/rerun-c-data.log
say() { echo "[$(date +%H:%M:%S)] $*" | tee -a $L; }
# Wait until the 1-minute load average stays under 3 for three checks in a row (other sessions share this machine).
quiet() { n=0; while [ $n -lt 3 ]; do l=$(uptime | awk -F'load averages: ' '{print $2}' | awk '{print $1}');
  if awk -v l="$l" 'BEGIN{exit !(l<3)}'; then n=$((n+1)); else n=0; fi; sleep 30; done; say "quiet: $(uptime)"; }
until grep -q "DONE" logs/candidates/rerun-b.log; do sleep 20; done
quiet
C="data-pgo-zjit,data-pgo-yjit,data-proposed-pgo-zjit,data-core-pgo-zjit,data-zjit,topn-pgo-zjit,topn-proposed-pgo-zjit,topn-core-pgo-zjit,pgo-zjit,core-pgo-zjit,allfair-core-pgo-zjit,proposed-pgo-zjit,allfair-proposed-pgo-zjit,py-dataclass,py-dataclass-jit,py-dataclass-mimalloc,py-dataclass-tc,py-nsmallest,py-nsmallest-jit,python-3.16a,python-3.16a-mimalloc,python-tc,python-tc-jit"
say "checksum pass"; uptime | tee -a $L
CHECK=1 ITERATIONS=1 INVOCATIONS=1 python3 bench/run_candidates.py web:ReportAggregate --only $C --round data-check --out logs/candidates/data-check.json >> $L 2>&1
for r in 1 2; do
  quiet; pmset -g batt | head -1 | tee -a $L; say "data round $r"
  python3 bench/run_candidates.py web:ReportAggregate --only $C --round clean-data-$r --out results/candidates-clean-data-$r.json >> $L 2>&1
done
uptime | tee -a $L; say "DONE"
