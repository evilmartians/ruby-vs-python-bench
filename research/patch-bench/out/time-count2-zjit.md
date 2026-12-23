# time-count2-zjit.md
executables: master::../../opt/ruby-master-fresh/bin/ruby --zjit ; patched::../../opt/ruby-master-count-alone/bin/ruby --zjit
== 2026-12-23 05:19:51 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby --zjit", "patched::../../opt/ruby-master-count-alone/bin/ruby --zjit"] ["../../src/ruby-count-alone/benchmark/array_count.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  5:22  up 29 days,  3:35, 24 users, load averages: 1.88 2.65 2.82
  5:25  up 29 days,  3:38, 24 users, load averages: 1.20 2.30 2.66
  5:27  up 29 days,  3:40, 24 users, load averages: 3.07 2.55 2.71
  5:28  up 29 days,  3:42, 24 users, load averages: 2.26 2.43 2.64
  6:34  up 29 days,  4:47, 24 users, load averages: 2.71 4.12 4.82

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| array_count_block | 14.7k | 34.0k | 2.32x | 2.16-2.41 |
| array_count_block_small | 16.493M | 46.986M | 2.85x | 2.84-2.94 |
| array_count_obj | 162.8k | 159.0k | 0.98x | 0.95-1.05 |
| array_count_small | 101.410M | 97.978M | 0.97x | 0.78-1.01 |

raw i/s per run:
  array_count_block master: 14.1k 15.1k 15.1k 14.1k 14.7k
  array_count_block patched: 34.0k 34.0k 32.6k 34.0k 33.1k
  array_count_block_small master: 16.440M 16.508M 16.493M 16.533M 15.918M
  array_count_block_small patched: 47.703M 48.248M 46.830M 46.986M 46.786M
  array_count_obj master: 163.7k 156.7k 162.8k 163.8k 152.4k
  array_count_obj patched: 154.8k 164.1k 157.0k 163.3k 159.0k
  array_count_small master: 97.954M 101.481M 101.410M 125.546M 97.772M
  array_count_small patched: 98.999M 86.648M 98.405M 97.978M 96.506M
