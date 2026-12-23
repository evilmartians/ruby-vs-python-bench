# time-count-interp.md
executables: master::../../opt/ruby-master-fresh/bin/ruby  ; patched::../../opt/ruby-master-count-alone/bin/ruby 
== 2026-12-23 00:56:39 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby ", "patched::../../opt/ruby-master-count-alone/bin/ruby "] ["../../src/ruby-count-alone/benchmark/array_count.yml", "../real-callers/array_count_real_callers.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  0:59  up 28 days, 23:12, 24 users, load averages: 2.34 2.93 3.51
  1:02  up 28 days, 23:15, 24 users, load averages: 1.82 2.68 3.31
  1:04  up 28 days, 23:17, 24 users, load averages: 3.59 2.92 3.32
  1:05  up 28 days, 23:18, 24 users, load averages: 1.47 2.35 3.05
  1:07  up 28 days, 23:20, 24 users, load averages: 1.70 2.15 2.89

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| array_count_block | 13.0k | 7.5k | 0.57x | 0.56-0.88 |
| array_count_block_small | 12.346M | 5.698M | 0.46x | 0.46-0.51 |
| array_count_obj | 163.4k | 163.0k | 1.00x | 0.99-1.00 |
| array_count_small | 99.999M | 48.780M | 0.49x | 0.36-0.53 |
| actionview_template_count_gt_1 | 331.5k | 226.3k | 0.68x | 0.65-0.73 |
| journey_route_score | 1.106M | 951.2k | 0.86x | 0.83-0.91 |
| discourse_reviewable_score_pending_count | 560.5k | 303.9k | 0.54x | 0.51-0.56 |

raw i/s per run:
  array_count_block master: 13.1k 12.8k 8.5k 13.1k 13.0k
  array_count_block patched: 7.6k 7.2k 7.5k 7.6k 7.4k
  array_count_block_small master: 12.346M 12.270M 12.346M 12.048M 12.346M
  array_count_block_small patched: 5.764M 6.231M 5.618M 5.698M 5.698M
  array_count_obj master: 162.0k 158.7k 164.0k 163.6k 163.4k
  array_count_obj patched: 162.6k 157.0k 164.3k 163.0k 163.1k
  array_count_small master: 105.266M 100.002M 99.999M 99.999M 95.241M
  array_count_small patched: 48.780M 36.364M 52.632M 48.780M 48.780M
  actionview_template_count_gt_1 master: 325.8k 310.7k 336.2k 331.5k 332.7k
  actionview_template_count_gt_1 patched: 222.9k 226.4k 230.1k 226.3k 217.7k
  journey_route_score master: 1.106M 1.103M 1.042M 1.109M 1.110M
  journey_route_score patched: 953.4k 960.3k 951.2k 917.4k 943.3k
  discourse_reviewable_score_pending_count master: 546.8k 560.5k 561.2k 560.4k 561.8k
  discourse_reviewable_score_pending_count patched: 303.9k 287.4k 312.7k 310.3k 302.9k
