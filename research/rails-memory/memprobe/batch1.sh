#!/bin/bash
# Rails experiments, single worker (cluster 1 worker, no preload), server CPUs 0-3, wrk CPUs 6-7, 30 s MIX=mix at c=8.
cd /data/fw/memprobe
export RUBYOPT=-r/data/fw/memprobe/probe.rb BOOTPROBE=1
JE=$(ls /usr/lib/x86_64-linux-gnu/libjemalloc.so.2)
for r in 1 2; do
  bash mp.sh run r$r-base-1x3 rails-o3-1x3
  MEMPROBE_NOYJIT=1 bash mp.sh run r$r-noyjit-1x3 rails-o3-1x3
  bash mp.sh run r$r-base-1x1 rails-o3-1x1
  MALLOC_ARENA_MAX=2 bash mp.sh run r$r-arena2-1x3 rails-o3-1x3
  LD_PRELOAD=$JE bash mp.sh run r$r-jemalloc-1x3 rails-o3-1x3
  MEMPROBE_NOYJIT=1 bash mp.sh run r$r-noyjit-1x1 rails-o3-1x1
  MEMPROBE_NOYJIT=1 MALLOC_ARENA_MAX=2 bash mp.sh run r$r-noyjit-arena2-1x3 rails-o3-1x3
done
bash mp.sh run r1-pgolto-1x3 rails-pgo-lto-1x3
bash /data/fw/fw.sh stop
echo BATCH1 DONE >> log.txt
