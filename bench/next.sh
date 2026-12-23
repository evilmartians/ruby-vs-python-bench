#!/usr/bin/env bash
set -u; cd "$(dirname "$0")/.."
step(){ name=$1; shift; echo "== $name start $(date '+%H:%M:%S') load: $(sysctl -n vm.loadavg)"
  "$@" > "logs/$name.log" 2>&1; echo "== $name exit $? $(date '+%H:%M:%S') load: $(sysctl -n vm.loadavg)"; }
step mem              python3 bench/mem_run.py
step web-ormhydrate   python3 bench/run.py web:OrmHydrate --out results/web-ormhydrate-utc.json
step conc-ormhydrate  python3 bench/conc_run.py --workloads OrmHydrate --out results/conc-ormhydrate-utc.json
echo "== next done $(date '+%H:%M:%S')"
