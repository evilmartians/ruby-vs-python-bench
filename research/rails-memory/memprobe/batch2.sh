#!/bin/bash
# Django experiments + 8-worker PSS runs + in-process GC/trim/dump experiments.
cd /data/fw/memprobe
export BOOTPROBE=1
G="-c /data/fw/memprobe/gconf.py"
for r in 1 2; do
  GUNICORN_CMD_ARGS="$G" bash mp.sh run r$r-django-sync-1 django-sync-1
  GUNICORN_CMD_ARGS="$G" bash mp.sh run r$r-djjinja-sync-1 django-jinja-sync-1
done
GUNICORN_CMD_ARGS="$G" bash mp.sh run r1-django-gthread-1x3 django-gthread-1x3
GUNICORN_CMD_ARGS="$G" PYTHONTRACEMALLOC=1 bash mp.sh run r1-django-tracemalloc django-sync-1
# in-process experiments on a loaded Django worker
GUNICORN_CMD_ARGS="$G" BOOTPROBE=0 bash mp.sh run x-django-trim django-sync-1
P=$(cat out/x-django-trim.pid)
bash mp.sh probe $P gc x-django-gc; cat out/py-$P-x-django-gc.txt >> log.txt
bash mp.sh probe $P trim x-django-trim; cat out/py-$P-x-django-trim.txt >> log.txt
# in-process experiments on a loaded Rails worker
export RUBYOPT=-r/data/fw/memprobe/probe.rb
BOOTPROBE=0 bash mp.sh run x-rails-gc rails-o3-1x3
P=$(cat out/x-rails-gc.pid)
bash mp.sh probe $P gc x-rails-gc 5; cat out/ruby-$P-x-rails-gc.txt >> log.txt
bash mp.sh probe $P trim x-rails-trim 5; cat out/ruby-$P-x-rails-trim.txt >> log.txt
bash mp.sh probe $P compact x-rails-compact 8; cat out/ruby-$P-x-rails-compact.txt >> log.txt
bash mp.sh probe $P trim x-rails-trim2 5; cat out/ruby-$P-x-rails-trim2.txt >> log.txt
BOOTPROBE=0 NOPROBE=1 bash mp.sh run x-rails-dump rails-o3-1x3
P=$(cat out/x-rails-dump.pid)
bash mp.sh probe $P dumpall x-rails-dump 40
$PWD/../py/bin/python3 agg_dump.py out/ruby-$P-x-rails-dump.json > out/x-rails-dump.agg 2>&1
# steady state check: 120 s of load
BOOTPROBE=0 bash mp.sh run long-base-1x3 rails-o3-1x3 120
MEMPROBE_NOYJIT=1 BOOTPROBE=0 bash mp.sh run long-noyjit-1x3 rails-o3-1x3 120
unset RUBYOPT
GUNICORN_CMD_ARGS="$G" BOOTPROBE=0 bash mp.sh run long-django-sync-1 django-sync-1 120
# 8-worker shapes from the whole-machine runs (Puma preloads when workers > 1)
WRK_C=32 BOOTPROBE=0 NOPROBE=1 bash mp.sh run w8-rails-8x3 rails-o3-8x3
M=$(pgrep -f '^puma [0-9]' | head -1); $PWD/../py/bin/python3 smaps.py $M "rails 8x3 master" > out/w8-rails-8x3-master.smaps
WRK_C=32 BOOTPROBE=0 NOPROBE=1 bash mp.sh run w8-django-sync-8 django-sync-8
M=$(pgrep -of 'gunicorn blogsite.wsgi'); $PWD/../py/bin/python3 smaps.py $M "django sync-8 master" > out/w8-django-sync-8-master.smaps
bash /data/fw/fw.sh stop
echo BATCH2 DONE >> log.txt
