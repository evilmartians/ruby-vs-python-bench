#!/usr/bin/env bash
set -u; cd "$(dirname "$0")/.."
step(){ name=$1; shift; echo "== $name start $(date '+%H:%M:%S') load: $(sysctl -n vm.loadavg)"
  "$@" > "logs/$name.log" 2>&1; echo "== $name exit $? $(date '+%H:%M:%S') load: $(sysctl -n vm.loadavg)"; }
step conc    python3 bench/conc_run.py
step kernels python3 bench/kernels_run.py
echo "== all done $(date '+%H:%M:%S')"
