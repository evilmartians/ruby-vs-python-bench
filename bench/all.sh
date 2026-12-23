#!/usr/bin/env bash
# Runs every timing suite one after another, logging the load average before each.
set -u; cd "$(dirname "$0")/.."; mkdir -p logs
step(){ name=$1; shift; echo "== $name start $(date '+%H:%M:%S') load: $(sysctl -n vm.loadavg)"
  "$@" > "logs/$name.log" 2>&1; echo "== $name exit $? $(date '+%H:%M:%S') load: $(sysctl -n vm.loadavg)"; }
step web            python3 bench/run.py web --out results/web.json
step awfy           python3 bench/run.py awfy --out results/awfy.json
step benchmarksgame python3 benchmarksgame/run.py
step conc           python3 bench/conc_run.py
step kernels        python3 bench/kernels_run.py
echo "== all done $(date '+%H:%M:%S')"
