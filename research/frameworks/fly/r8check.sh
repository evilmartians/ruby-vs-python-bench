#!/bin/bash
# r8check.sh [rounds]: repeat r8's Pitchfork measurement on the bench machine itself (wrk local, same mixed load as
# whole.sh), and print every process with its Pitchfork title (generation, requests served) next to RSS, PSS and
# private dirty, so a snapshot that lands just after a refork shows up as such.
set -u
for r in $(seq ${1:-3}); do
  order=${CONFIGS:-"rails-r40o3-8x1-pitchfork-jemalloc rails-o3-8x1-pitchfork-jemalloc"}; [ $((r % 2)) = 0 ] && order=$(echo $order | tr ' ' '\n' | tac | tr '\n' ' ')
  for c in $order; do
    port=$(/data/fw/fw.sh serve $c | tail -1)
    toks=$(/data/fw/fw.sh tokens $port rails)
    export MIX=mix APPKIND=rails COOKIE="$(echo "$toks" | sed -n 's/^COOKIE=//p')" TOKEN="$(echo "$toks" | sed -n 's/^TOKEN=//p')"
    wrk -t4 -c32 -d20s -s /data/fw/load.lua http://localhost:$port > /dev/null
    for conc in 32 64; do echo "$c r$r c$conc $(wrk -t4 -c$conc -d30s -s /data/fw/load.lua http://localhost:$port | grep -o 'RESULT rps=[0-9.]*')"; done
    sleep 2
    for p in $(pgrep -f '^pitchfork'); do
      printf "  %-58s %s\n" "$(tr '\0' ' ' < /proc/$p/cmdline | cut -c1-58)" "$(awk '/^Rss:/{r=$2} /^Pss:/{s=$2} /^Private_Dirty:/{d=$2} END{printf "rss %3d pss %3d privdirty %3d MB", r/1024, s/1024, d/1024}' /proc/$p/smaps_rollup)"
    done
    /data/fw/fw.sh rss | tail -1
    /data/fw/fw.sh stop > /dev/null
  done
done
