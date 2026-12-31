#!/bin/bash
# idleprobe.sh <config> [rounds]: r8check.sh's load and timing with no probe code running during the load. After the
# load, read every Pitchfork process's pagemap from outside, then have two workers dump their heap (HEAPPROBE=dump)
# and split their memory into Ruby heap vs other anonymous memory, shared with the mold vs private (pagemap.rb).
set -u
c=$1
for r in $(seq ${2:-1}); do
  rm -rf /tmp/probe; mkdir -p /tmp/probe
  port=$(HEAPPROBE=dump /data/fw/fw.sh serve $c | tail -1)
  toks=$(/data/fw/fw.sh tokens $port rails)
  export MIX=mix APPKIND=rails COOKIE="$(echo "$toks" | sed -n 's/^COOKIE=//p')" TOKEN="$(echo "$toks" | sed -n 's/^TOKEN=//p')"
  wrk -t4 -c32 -d20s -s /data/fw/load.lua http://localhost:$port > /dev/null
  for conc in 32 64; do echo "$c r$r c$conc $(wrk -t4 -c$conc -d30s -s /data/fw/load.lua http://localhost:$port | grep -o 'RESULT rps=[0-9.]*')"; done
  sleep 2
  for p in $(pgrep -f '^pitchfork'); do
    printf "  %-50s %s\n" "$(tr '\0' ' ' < /proc/$p/cmdline | cut -c1-50)" "$(awk '/^Pss:/{s=$2} /^Private_Dirty:/{d=$2} END{printf "pss %3d privdirty %3d MB", s/1024, d/1024}' /proc/$p/smaps_rollup)"
  done
  pids=$(pgrep -f '^pitchfork .*worker' | head -2)
  for p in $pids; do ruby /data/fw/pagemap.rb snap $p /tmp/probe/$p.snap; touch /tmp/probe/dump-$p; done
  for i in $(seq 300); do curl -s -o /dev/null http://localhost:$port/; n=0; for p in $pids; do [ -f /tmp/probe/$p.heap.json ] && n=$((n+1)); done; [ $n = 2 ] && break; done
  /data/fw/fw.sh stop > /dev/null
  for p in $pids; do ruby /data/fw/pagemap.rb report $p /tmp/probe/$p.snap /tmp/probe/$p.heap.json; done
done
