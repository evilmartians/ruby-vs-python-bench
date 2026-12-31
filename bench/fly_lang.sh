#!/bin/bash
# fly_lang.sh smoke|full: Ruby 4.1.0 against Python 3.15.3 on the Fly bench machine (configs: bench/fly_configs.py).
# Harness copy in /data/rvp; Benchmarks Game inputs from benchmarksgame/make_inputs.sh. Results in /data/rvp/results.
set -u
cd /data/rvp; mkdir -p results; export BENCH_CONFIGS=fly
PY=/data/fw/py/bin/python3   # runs the harness only
ALL=ruby-4.1.0,ruby-4.1.0-yjit,ruby-4.1.0-zjit,ruby-4.1.0-pgo-yjit,ruby-4.1.0-pgo-zjit,python-3.15.3,python-3.15.3-jit,python-3.15.3-ft,python-3.15.3-tc
BG=ruby-4.1.0-yjit,ruby-4.1.0-zjit,ruby-4.1.0-pgo-yjit,ruby-4.1.0-pgo-zjit,python-3.15.3,python-3.15.3-jit,python-3.15.3-tc
quiet() { while awk '{exit !($1 >= 1.0)}' /proc/loadavg; do sleep 15; done; }
case $1 in
  smoke)
    ITERATIONS=2 INVOCATIONS=1 $PY bench/run.py web:JsonApi,SessionSign awfy:Richards --only $ALL --out results/smoke.json
    $PY benchmarksgame/run.py --only $BG --tests pidigits,regex-redux --reps 1 --small ;;
  full)
    quiet; echo "start $(date -u) load $(cut -d' ' -f1-3 /proc/loadavg)"
    $PY bench/run.py web awfy --only $ALL --out results/fly-web-awfy.json
    quiet; echo "bg $(date -u) load $(cut -d' ' -f1-3 /proc/loadavg)"
    $PY benchmarksgame/run.py --only $BG --reps 3
    cp results/benchmarksgame.json results/fly-benchmarksgame.json
    echo "done $(date -u)" ;;
esac
