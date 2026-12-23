#!/usr/bin/env bash
# Memory and throughput of a one-endpoint JSON API: FastAPI (Uvicorn) and the same
# app in Roda (Puma). Unlike the other suites this needs third-party packages:
#   python3 -m venv venv && ./venv/bin/pip install fastapi "uvicorn[standard]"
#   gem install roda puma        # for the Ruby you test
# and oha (brew install oha). Servers run one at a time over 127.0.0.1 (Uvicorn
# listens on IPv4 only). Memory is RSS of the server process, idle and after 31k
# requests at 20 connections.
set -u; cd "$(dirname "$0")"; V=${VENV:-./venv}; RUBY_BIN=${RUBY_BIN:-}
rss(){ ps -o rss= -p "$1" | awk '{printf "%.1f", $1/1024}'; }
run(){ name=$1; port=$2; shift 2; "$@" >/dev/null 2>&1 & pid=$!
  for i in $(seq 1 100); do curl -sf 127.0.0.1:$port/users/1 >/dev/null && break; sleep 0.2; done
  idle=$(rss $pid); oha -n 1000 -c 20 --no-tui --output-format quiet http://127.0.0.1:$port/users/42 >/dev/null 2>&1
  rps=$(oha -n 30000 -c 20 --no-tui --output-format json http://127.0.0.1:$port/users/42 | python3 -I -c "import json,sys;print(round(json.load(sys.stdin)['summary']['requestsPerSec']))")
  after=$(rss $pid); kill $pid; wait $pid 2>/dev/null
  printf "%s\tidle %s MB\tafter 31k %s MB\t%s req/s\n" "$name" "$idle" "$after" "$rps"; }
run "FastAPI def, uvicorn h11" 8301 $V/bin/uvicorn fastapi_app:app --host 127.0.0.1 --port 8301 --http h11 --loop asyncio --log-level warning --no-access-log
run "FastAPI async, uvloop+httptools" 8304 $V/bin/uvicorn fastapi_app_async:app --host 127.0.0.1 --port 8304 --loop uvloop --http httptools --log-level warning --no-access-log
run "Roda + Puma 5 threads" 8302 ${RUBY_BIN:+$RUBY_BIN/}puma -t 5:5 -b tcp://127.0.0.1:8302 -e production roda_config.ru
run "Roda + Puma 5 threads + YJIT" 8303 env RUBY_YJIT_ENABLE=1 ${RUBY_BIN:+$RUBY_BIN/}puma -t 5:5 -b tcp://127.0.0.1:8303 -e production roda_config.ru
