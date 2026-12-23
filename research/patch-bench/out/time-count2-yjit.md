# time-count2-yjit.md
executables: master::../../opt/ruby-master-fresh/bin/ruby --yjit ; patched::../../opt/ruby-master-count-alone/bin/ruby --yjit
== 2026-12-23 05:07:49 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby --yjit", "patched::../../opt/ruby-master-count-alone/bin/ruby --yjit"] ["../../src/ruby-count-alone/benchmark/array_count.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  5:10  up 29 days,  3:23, 24 users, load averages: 2.80 2.78 2.90
  5:12  up 29 days,  3:25, 24 users, load averages: 3.98 3.01 2.97
  5:14  up 29 days,  3:27, 24 users, load averages: 2.48 2.75 2.87
  5:17  up 29 days,  3:31, 24 users, load averages: 2.60 2.84 2.89
  5:19  up 29 days,  3:32, 24 users, load averages: 4.34 3.24 3.03

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| array_count_block | 15.2k | 13.9k | 0.91x | 0.85-0.94 |
| array_count_block_small | 16.732M | 14.483M | 0.87x | 0.82-0.89 |
| array_count_obj | 163.7k | 163.8k | 1.00x | 0.93-1.07 |
| array_count_small | 100.822M | 100.335M | 1.00x | 0.84-1.20 |

raw i/s per run:
  array_count_block master: 14.8k 15.2k 15.3k 15.1k 15.2k
  array_count_block patched: 13.9k 13.9k 13.0k 13.9k 13.9k
  array_count_block_small master: 16.614M 16.820M 16.652M 16.836M 16.732M
  array_count_block_small patched: 14.728M 14.483M 14.620M 13.744M 13.829M
  array_count_obj master: 156.6k 152.9k 164.2k 163.7k 163.9k
  array_count_obj patched: 164.0k 163.8k 153.3k 163.5k 164.0k
  array_count_small master: 99.273M 94.754M 100.822M 100.852M 102.130M
  array_count_small patched: 100.323M 106.065M 100.335M 120.928M 85.367M
