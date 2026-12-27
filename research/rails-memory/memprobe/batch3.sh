#!/bin/bash
cd /data/fw/memprobe
export RUBYOPT=-r/data/fw/memprobe/probe.rb
JE=/usr/lib/x86_64-linux-gnu/libjemalloc.so.2
# 1. request-count matched YJIT off (60 s at ~90 rps ~ 5.4k requests, like 30 s with YJIT)
for r in 1 2; do MEMPROBE_NOYJIT=1 bash mp.sh run m$r-noyjit-60s-1x3 rails-o3-1x3 60; done
# 2. Process.warmup in the worker at boot, then load
BOOTMODE=warmup bash mp.sh run warmup-1x3 rails-o3-1x3
# 3. GC heap tuning: free more empty pages
RUBY_GC_HEAP_FREE_SLOTS_MAX_RATIO=0.10 RUBY_GC_HEAP_FREE_SLOTS_GOAL_RATIO=0.20 bash mp.sh run gcfree-1x3 rails-o3-1x3
# 4. jemalloc heap profile at boot and after load
LD_PRELOAD=$JE MALLOC_CONF=prof:true,lg_prof_sample:12 BOOTMODE=jdump bash mp.sh run jeprof-1x3 rails-o3-1x3
P=$(cat out/jeprof-1x3.pid); bash mp.sh probe $P jdump jeprof-1x3-load 8
jeprof --text /data/r41/opt/o3/bin/ruby out/ruby-$P-jeprof-1x3-boot.heap > out/jeprof-boot.txt 2>&1
jeprof --text /data/r41/opt/o3/bin/ruby out/ruby-$P-jeprof-1x3-load.heap > out/jeprof-load.txt 2>&1
jeprof --text --base=out/ruby-$P-jeprof-1x3-boot.heap /data/r41/opt/o3/bin/ruby out/ruby-$P-jeprof-1x3-load.heap > out/jeprof-delta.txt 2>&1
jeprof --text --cum /data/r41/opt/o3/bin/ruby out/ruby-$P-jeprof-1x3-load.heap > out/jeprof-load-cum.txt 2>&1
bash /data/fw/fw.sh stop
echo BATCH3 DONE >> log.txt
