#!/bin/bash
# Worker memory by JIT mode and framework, on the Fly bench machine.
# Usage: zm.sh run <label> <fw-config> <jit: yjit|zjit|none|-> ; zm.sh matrix [rounds]
# One worker serves the mix (wrk c8 on CPUs 6-7, server on 0-3). Memory of that worker is read at boot,
# after 60 s and after 240 s of load; then the probe writes GC, YJIT/ZJIT and coverage stats.
set -uo pipefail
M=/data/fw/memprobe; F=/data/fw
source <(sed -n '/^pids()/,/^}/p; /^master()/,/^}/p; /^rollup()/,/^}/p; /^probe()/,/^}/p' $M/mp.sh)
log() { echo "$(date -u '+%F %T') $*" | tee -a $M/zm-log.txt; }

load() { # port kind seconds
  eval "$(bash $F/fw.sh tokens $1 $2)"
  MIX=mix APPKIND=$2 COOKIE=$COOKIE TOKEN=$TOKEN taskset -c 6,7 wrk -t2 -c8 -d${3}s -s $F/load.lua http://[::1]:$1 | grep RESULT
}

run() { # label config jit
  local label=$1 cfg=$2 jit=$3 kind=${2%%-*} port w first res
  local ropt="-r$M/probe.rb"; [ "${COVERAGE:-0}" = 1 ] && ropt="-r$M/cov_start.rb $ropt"
  case $jit in
    yjit) export RUBYOPT="$ropt"; unset MEMPROBE_NOYJIT ;;
    zjit) export RUBYOPT="$ropt --zjit" MEMPROBE_NOYJIT=1 ;;
    none) export RUBYOPT="$ropt" MEMPROBE_NOYJIT=1 ;;
    -)    unset RUBYOPT MEMPROBE_NOYJIT ;;   # Python
  esac
  [ "$kind" = django ] || [ "$kind" = fastapi ] && export GUNICORN_CMD_ARGS="-c $M/gconf.py"
  port=$(CPUS=0-3 bash $F/fw.sh serve $cfg | tail -1); sleep 5
  w=$(pids); first=${w%% *}
  log "$label $cfg jit=$jit boot worker=$first $(rollup $first)"
  res=$(load $port $kind 60); sleep 3
  log "$label $cfg jit=$jit after 60s worker=$first $(rollup $first) | $res"
  res=$(load $port $kind 180); sleep 3
  log "$label $cfg jit=$jit after 240s worker=$first $(rollup $first) | $res"
  echo "stats $label" > $M/ctl; kill -URG $first; sleep 8
  log "$label stats file: $(ls -t $M/out/*-$label.txt 2>/dev/null | head -1)"
  bash $F/fw.sh stop > /dev/null
  unset RUBYOPT MEMPROBE_NOYJIT GUNICORN_CMD_ARGS
}

matrix() { # rounds
  local rounds=${1:-2}
  local runs=${RUNS:-"rails-o3-1x3:yjit rails-o3-1x3:zjit rails-o3-1x3:none rails-lazy-1x3:yjit rails-lazy-1x3:none roda-o3-1x3:yjit roda-o3-1x3:zjit roda-o3-1x3:none django-sync-1:- fastapi-1:-"}
  for r in $(seq $rounds); do
    local order=$runs; [ $((r % 2)) = 0 ] && order=$(echo $runs | tr ' ' '\n' | tac | tr '\n' ' ')
    for x in $order; do run "r$r-${x%%:*}-${x##*:}" ${x%%:*} ${x##*:}; done
  done
  log "matrix done"
}
"$@"
