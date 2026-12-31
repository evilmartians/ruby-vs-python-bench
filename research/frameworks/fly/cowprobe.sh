#!/bin/bash
# Serve a config, load it for 40 s with GETs, then break down each Pitchfork/Puma worker's memory by mapping kind.
set -u
c=$1
/data/fw/fw.sh serve $c > /dev/null; sleep 30
cat /root/load.lua > /dev/null 2>&1 || cp /data/fw/load.lua /root/load.lua 2>/dev/null
MIX=index APPKIND=rails wrk -t2 -c16 -d40s -s /data/fw/load.lua http://localhost:3000 2>&1 | grep -E "Requests/sec"
sleep 2
for p in $(pgrep -f "puma: cluster worker|^pitchfork .*worker"); do
  awk -v pid=$p '
    /^[0-9a-f]+-[0-9a-f]+ / { perm=$2; name=$6; kind = (name=="") ? (perm ~ /x/ ? "anon-exec(JIT)" : "anon") : (name ~ /^\[/ ? name : (name ~ /\.so/ ? "so" : "file")); next }
    /^Rss:/ { rss[kind]+=$2 } /^Pss:/ { pss[kind]+=$2 } /^Private_Dirty:/ { pd[kind]+=$2 } /^Shared_Dirty:/ { sd[kind]+=$2 }
    END { printf "pid %s:", pid; for (k in rss) if (rss[k] > 2048) printf "  %s rss=%d pss=%d privdirty=%d shdirty=%d", k, rss[k]/1024, pss[k]/1024, pd[k]/1024, sd[k]/1024; print "" }' /proc/$p/smaps
done | head -3
/data/fw/fw.sh stop > /dev/null
