# time-count2-interp.md
executables: master::../../opt/ruby-master-fresh/bin/ruby  ; patched::../../opt/ruby-master-count-alone/bin/ruby 
== 2026-12-23 04:54:06 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby ", "patched::../../opt/ruby-master-count-alone/bin/ruby "] ["../../src/ruby-count-alone/benchmark/array_count.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  4:55  up 29 days,  3:08, 24 users, load averages: 1.90 2.41 2.97
  4:57  up 29 days,  3:10, 24 users, load averages: 3.65 2.73 3.02
  4:59  up 29 days,  3:12, 24 users, load averages: 2.34 2.52 2.89
  5:04  up 29 days,  3:17, 24 users, load averages: 1.66 2.49 2.82
  5:07  up 29 days,  3:20, 24 users, load averages: 1.62 2.63 2.88

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| array_count_block | 12.4k | 7.4k | 0.60x | 0.54-0.68 |
| array_count_block_small | 12.180M | 5.828M | 0.48x | 0.47-0.52 |
| array_count_obj | 163.2k | 163.3k | 1.00x | 0.93-1.00 |
| array_count_small | 100.057M | 50.146M | 0.50x | 0.46-0.60 |

raw i/s per run:
  array_count_block master: 12.2k 13.1k 13.2k 11.3k 12.4k
  array_count_block patched: 7.4k 8.0k 7.1k 7.8k 7.4k
  array_count_block_small master: 12.180M 11.441M 12.241M 12.122M 12.180M
  array_count_block_small patched: 5.677M 5.950M 5.952M 5.651M 5.828M
  array_count_obj master: 163.7k 162.7k 163.8k 163.2k 163.2k
  array_count_obj patched: 163.9k 158.1k 152.4k 163.3k 163.3k
  array_count_small master: 100.185M 83.710M 100.057M 100.561M 99.640M
  array_count_small patched: 53.230M 50.146M 49.260M 52.947M 46.130M
