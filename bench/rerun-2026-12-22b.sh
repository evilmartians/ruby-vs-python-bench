#!/bin/zsh
# Clean timed rerun on mains power, after every research build finished (Dec 22, evening).
# Stock rows, fair variants, and each proposed patch against its own unpatched build.
set -u
cd ~/Projects/ruby-vs-python-bench
L=logs/candidates/rerun-b.log; mkdir -p logs/candidates
say() { echo "[$(date +%H:%M:%S)] $*" | tee -a $L; }
pw() { pmset -g batt | head -1 | tee -a $L; pmset -g | grep lowpowermode | tee -a $L; uptime | tee -a $L; }
PY="python-3.16a,python-3.16a-jit,python-3.16a-ft,python-3.16a-mimalloc,python-3.16a-jit-mimalloc,python-tc,python-tc-mimalloc,python-tc-jit"
RB="ruby-4.1dev-yjit,ruby-4.1dev-zjit,fresh-yjit,fresh-zjit,pgo-yjit,pgo-zjit,allfair-pgo-yjit,allfair-pgo-zjit"
PROP="proposed-pgo-zjit,proposed-pgo-yjit,allfair-proposed-pgo-zjit,core-pgo-zjit,core-pgo-yjit,allfair-core-pgo-zjit,gsub-pgo-yjit,gsub-pgo-zjit,allfair-gsub-pgo-yjit,allfair-gsub-pgo-zjit,osslfix-pgo-yjit,osslfix-pgo-zjit,osslbase-pgo-yjit"
CP="py-hmac-digest,py-hmac-digest-jit,py-hmac-digest-mimalloc,hmac-template-pgo-zjit,py-hmac-copy,py-hmac-copy-jit,topn-pgo-zjit,py-nsmallest,py-nsmallest-jit,data-zjit,py-dataclass,py-dataclass-jit,trs-pgo-yjit"
for r in 1 2; do
  sleep 30; pw; say "web round $r"
  python3 bench/run_candidates.py web --round clean-web-$r --only $RB,$PY,$PROP,$CP --out results/candidates-clean-web-$r.json >> $L 2>&1
done
pw; say "awfy round: thresholds + alt impls"
python3 bench/run_candidates.py awfy --round clean-awfy --only ruby-4.1dev-yjit,ruby-4.1dev-zjit,pgo-yjit,pgo-zjit,core-pgo-zjit,yjit-thr1,zjit-thr1,pgo-yjit-thr1,pgo-zjit-thr1,python-3.16a,python-3.16a-jit,python-3.16a-mimalloc,python-tc,spinel-awfy,monoruby,truffleruby-native,jruby-10.1,pypy-3.12,graalpy-native --out results/candidates-clean-awfy.json >> $L 2>&1
pw; say "web alt-impl round"
python3 bench/run_candidates.py web --round clean-web-alt --only pgo-zjit,python-3.16a,spinel-web,spinel-web-O3,monoruby,truffleruby-native,truffleruby-jvm,jruby-10.1,zruby,pypy-3.12,graalpy-native --out results/candidates-clean-web-alt.json >> $L 2>&1
pw; say "benchmarks game candidates"
python3 bench/bg_candidates.py --round clean-bg >> $L 2>&1
pw; say "DONE"
