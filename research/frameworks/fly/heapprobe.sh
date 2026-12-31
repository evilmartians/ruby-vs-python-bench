#!/bin/bash
# heapprobe.sh <config>: serve a Pitchfork config with HEAPPROBE=1, load it for $DUR seconds ($MIX: index = GET /,
# mix = whole.sh's mixed load with form posts), then report each worker snapshot the config took during the load
# (rails_blog/config/pitchfork.rb), plus a snapshot of the same workers 2 s after the load: Ruby heap vs other
# anonymous memory, and shared with the mold vs private to the worker (pagemap.rb).
set -u
c=$1; out=/data/probe/$c-${MIX:=index}; rm -rf /tmp/probe $out; mkdir -p /tmp/probe $out
export HEAPPROBE=1 HEAPPROBE_AT=${AT:-300,900} HEAPPROBE_GEN=${GEN:-3}
port=$(/data/fw/fw.sh serve $c | tail -1); sleep 5
export APPKIND=rails MIX
if [ $MIX = mix ]; then toks=$(/data/fw/fw.sh tokens $port rails)
  export COOKIE="$(echo "$toks" | sed -n 's/^COOKIE=//p')" TOKEN="$(echo "$toks" | sed -n 's/^TOKEN=//p')"; fi
p=$(pgrep -f '^pitchfork .*mold' | head -1); echo "jemalloc maps in mold: $(grep -c jemalloc /proc/$p/maps)"
wrk -t4 -c32 -d${DUR:-60}s -s /data/fw/load.lua http://localhost:$port 2>&1 | grep -E "Requests/sec"
sleep 2
for p in $(pgrep -f '^pitchfork'); do
  printf "  %-50s %s\n" "$(tr '\0' ' ' < /proc/$p/cmdline | cut -c1-50)" "$(awk '/^Pss:/{s=$2} /^Private_Dirty:/{d=$2} END{printf "pss %3d privdirty %3d MB", s/1024, d/1024}' /proc/$p/smaps_rollup)"
done
for s in /tmp/probe/*-r900-*.snap; do pid=${s##*-}; pid=${pid%.snap}; [ -d /proc/$pid ] && ruby /data/fw/pagemap.rb snap $pid /tmp/probe/idle-$pid.snap; done
/data/fw/fw.sh stop > /dev/null
for s in $(ls /tmp/probe/g*.snap | sort -V); do n=${s%.snap}; ruby /data/fw/pagemap.rb report $(basename $n) $s $n.heap.json | head -1; done
for s in /tmp/probe/idle-*.snap; do pid=${s#*idle-}; pid=${pid%.snap}; ruby /data/fw/pagemap.rb report "idle(2s after load)-$pid" $s $(ls /tmp/probe/*-r900-$pid.heap.json) | head -1; done
cp /tmp/probe/ts-* /tmp/probe/*.gc.json $out/ 2>/dev/null
