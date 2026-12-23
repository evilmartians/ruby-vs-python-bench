#!/bin/zsh
# Mains-power rerun after the battery-throttled round 1. Build first, then time on an idle machine.
set -u
cd ~/Projects/ruby-vs-python-bench
L=logs/candidates/rerun.log; mkdir -p logs/candidates
say() { echo "[$(date +%H:%M:%S)] $*" | tee -a $L; }
pw() { pmset -g batt | head -1 | tee -a $L; pmset -g | grep lowpowermode | tee -a $L; uptime | tee -a $L; }
say "build CPython 096bd53 with --with-tail-call-interp, same flags as opt/python-main"
rm -rf src/cpython-tc && cp -c -R src/cpython src/cpython-tc && cd src/cpython-tc && (make distclean >/dev/null 2>&1 || true)
nice -n 10 ./configure --prefix=$HOME/Projects/ruby-vs-python-bench/opt/python-main-tc --enable-optimizations --with-lto \
  --enable-experimental-jit=yes-off --with-tail-call-interp --with-openssl=/opt/homebrew/opt/openssl@3 \
  PKG_CONFIG_PATH=/opt/homebrew/opt/xz/lib/pkgconfig:/opt/homebrew/opt/readline/lib/pkgconfig:/opt/homebrew/opt/libffi/lib/pkgconfig \
  > ../../logs/py-tc-configure.log 2>&1 && nice -n 10 make -j10 > ../../logs/py-tc-make.log 2>&1 && make install > ../../logs/py-tc-install.log 2>&1
cd ~/Projects/ruby-vs-python-bench
if [ -x opt/python-main-tc/bin/python3 ]; then say "tail-call build OK: $(opt/python-main-tc/bin/python3 -VV)"; TC=python-tc,python-tc-mimalloc,python-tc-jit,; else say "tail-call build FAILED, see logs/py-tc-*.log"; TC=; fi
PYROWS="${TC}python-3.16a,python-3.16a-jit,python-3.16a-ft,python-3.16a-mimalloc,python-3.16a-jit-mimalloc"
RB="fresh-yjit,fresh-zjit,pgo-yjit,pgo-zjit,lto-yjit,ruby-4.1dev-yjit,ruby-4.1dev-zjit"
VAR="allfair-pgo-yjit,allfair-pgo-zjit,allfair-yjit,allfair-zjit,routermatchp-zjit,hmac-template-pgo-zjit,hmac-template-zjit,py-hmac-copy,py-hmac-copy-jit,topn-pgo-zjit,py-nsmallest,py-nsmallest-jit,data-zjit,py-dataclass,py-dataclass-jit,trs-pgo-yjit"
PROJ="zjitfix-zjit,zjitfix-prelude-inl,allfair-zjitfix-prelude-inl"
for r in 1 2; do
  sleep 60; pw; say "web round $r"
  python3 bench/run_candidates.py web --round mains-web-$r --only $RB,$PYROWS,$VAR,$PROJ --out results/candidates-mains-web-$r.json >> $L 2>&1
done
pw; say "awfy round: thresholds + alt impls"
python3 bench/run_candidates.py awfy --round mains-awfy --only ruby-4.1dev-yjit,ruby-4.1dev-zjit,pgo-yjit,pgo-zjit,yjit-thr1,zjit-thr1,pgo-yjit-thr1,pgo-zjit-thr1,python-3.16a,python-3.16a-jit,python-3.16a-mimalloc,${TC}spinel-awfy,monoruby,truffleruby-native,jruby-10.1,pypy-3.12,graalpy-native --out results/candidates-mains-awfy.json >> $L 2>&1
pw; say "web alt-impl round"
python3 bench/run_candidates.py web --round mains-web-alt --only pgo-zjit,python-3.16a,spinel-web,spinel-web-O3,monoruby,truffleruby-native,truffleruby-jvm,jruby-10.1,zruby,pypy-3.12,graalpy-native --out results/candidates-mains-web-alt.json >> $L 2>&1
pw; say "benchmarks game candidates"
python3 bench/bg_candidates.py >> $L 2>&1
pw; say "DONE"
