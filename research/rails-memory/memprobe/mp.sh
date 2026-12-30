#!/bin/bash
# Memory probe driver. Usage: mp.sh run <label> <fw-config> [load-seconds]   (env vars such as MALLOC_ARENA_MAX pass to the server)
#                            mp.sh probe <pid> <mode> <tag> ; mp.sh smaps <pid> <label> ; mp.sh pids
set -uo pipefail
M=/data/fw/memprobe; F=/data/fw; PY=$F/py/bin/python3; OUT=$M/out; mkdir -p $OUT
log() { echo "$(date -u '+%F %T') $*" | tee -a $M/log.txt; }

pids() { # worker pids: puma cluster workers, else puma single, else gunicorn children
  local w; w=$(pgrep -f "puma: cluster worker" | tr '\n' ' ')
  [ -z "$w" ] && w=$(pgrep -f "^puma [0-9]" | tr '\n' ' ')
  [ -z "$w" ] && { local m; m=$(pgrep -of "gunicorn blogsite.wsgi"); [ -n "$m" ] && w=$(pgrep -P $m | tr '\n' ' '); }
  [ -z "$w" ] && { local m; m=$(pgrep -of "[b]in/fastapi run"); [ -n "$m" ] && { w=$(pgrep -f "[m]ultiprocessing.spawn import spawn_main" | tr '\n' ' '); [ -z "$w" ] && w=$m; }; }
  echo $w
}
master() { pgrep -f "^puma [0-9]" | head -1; pgrep -of "gunicorn blogsite.wsgi"; }

rollup() { awk '/^Rss:/{r=$2}/^Pss:/{s=$2}/^Private_Clean:/{pc=$2}/^Private_Dirty:/{pd=$2}/^Anonymous:/{a=$2} END{printf "rss=%.1f pss=%.1f uss=%.1f anon=%.1f MB", r/1024, s/1024, (pc+pd)/1024, a/1024}' /proc/$1/smaps_rollup; }

probe() { # pid mode tag
  echo "$2 $3" > $M/ctl; kill -URG $1; sleep ${4:-3}
}

load() { # port kind seconds
  eval "$(bash $F/fw.sh tokens $1 $2)"
  MIX=mix APPKIND=$2 COOKIE=$COOKIE TOKEN=$TOKEN taskset -c 6,7 wrk -t2 -c${WRK_C:-8} -d${3}s -s $F/load.lua http://[::1]:$1 | grep RESULT
}

run() { # label config [seconds]
  local label=$1 cfg=$2 secs=${3:-30} port kind
  port=$(CPUS=0-3 bash $F/fw.sh serve $cfg | tail -1); kind=${cfg%%-*}
  sleep 3
  local w; w=$(pids); local first=${w%% *}
  log "$label $cfg boot worker=$first $(rollup $first) env: MALLOC_ARENA_MAX=${MALLOC_ARENA_MAX:-} LD_PRELOAD=${LD_PRELOAD:-} NOYJIT=${MEMPROBE_NOYJIT:-}"
  [ -n "${BOOTMODE:-}" ] && { probe $first $BOOTMODE $label-boot 8; log "$label after $BOOTMODE at boot $(rollup $first)"; }
  [ "${BOOTPROBE:-0}" = 1 ] && { $PY $M/smaps.py $first "$label boot" > $OUT/$label-boot.smaps; probe $first stats $label-boot; }
  if [ "$secs" != 0 ]; then
    local res; res=$(load $port $kind $secs); sleep 5
    w=$(pids); first=${w%% *}
    log "$label $cfg after ${secs}s load worker=$first $(rollup $first) | $res"
    for p in $w; do log "  $label worker $p $(rollup $p)"; done
    local mp; mp=$(master); [ -n "$mp" ] && log "  $label master $mp $(rollup $mp)"
    $PY $M/smaps.py $first "$label after load" -v > $OUT/$label-load.smaps
    [ "${NOPROBE:-0}" = 1 ] || probe $first stats $label-load
  fi
  echo $first > $OUT/$label.pid
}
"$@"
