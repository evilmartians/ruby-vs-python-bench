#!/bin/bash
# Whole-machine runs, driven from a laptop: servers on the bench machine, wrk on the loadgen machine over Fly's private network.
# Usage: BENCH_ID=<machine> LOAD_ID=<machine> whole.sh <app> <bench-ip6> [rounds]
set -uo pipefail
APP=$1 IP=$2 ROUNDS=${3:-3}
CONFIGS=${CONFIGS:-"rails-o3-8x3 rails-pgo-lto-8x3 django-sync-8 django-sync-17 django-gthread-8x3"}
OUT=${OUT:-$(dirname "$0")/results}; mkdir -p "$OUT"
b() { flyctl ssh console -a "$APP" --machine "$BENCH_ID" -C "$1" 2>/dev/null; }
l() { flyctl ssh console -a "$APP" --machine "$LOAD_ID" -C "$1" 2>/dev/null; }
log() { echo "$(date -u '+%F %T') $*" | tee -a "$OUT/whole.txt"; }
for r in $(seq "$ROUNDS"); do
  order=$CONFIGS; [ $((r % 2)) = 0 ] && order=$(echo $CONFIGS | tr ' ' '\n' | tail -r | tr '\n' ' ')
  for c in $order; do
    port=$(b "/data/fw/fw.sh serve $c" | tail -1 | tr -d '\r')
    kind=${c%%-*}
    toks=$(b "/data/fw/fw.sh tokens $port $kind" | tr -d '\r')
    cookie=$(echo "$toks" | sed -n 's/^COOKIE=//p'); token=$(echo "$toks" | sed -n 's/^TOKEN=//p')
    printf "export MIX=mix APPKIND=%s COOKIE='%s' TOKEN='%s'\n" "$kind" "$cookie" "$token" | flyctl ssh console -a "$APP" --machine "$LOAD_ID" -C "sh -c 'cat > /root/env.sh'" > /dev/null 2>&1
    l "sh -c '. /root/env.sh && wrk -t4 -c32 -d20s -s /root/load.lua http://[$IP]:$port > /dev/null'"
    for conc in 32 64; do
      load=$(b "cut -d' ' -f1-3 /proc/loadavg" | tr -d '\r')
      res=$(l "sh -c '. /root/env.sh && wrk -t4 -c$conc -d30s --latency -s /root/load.lua http://[$IP]:$port'" | grep RESULT | tr -d '\r')
      log "whole $c c$conc r$r load-before $load | $res"
    done
    log "whole $c r$r rss $(b '/data/fw/fw.sh rss' | tr -d '\r')"
    b "/data/fw/fw.sh stop" > /dev/null
  done
done
log "whole done"
