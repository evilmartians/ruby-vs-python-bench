# time-count-yjit.md
executables: master::../../opt/ruby-master-fresh/bin/ruby --yjit ; patched::../../opt/ruby-master-count-alone/bin/ruby --yjit
== 2026-12-23 01:07:32 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby --yjit", "patched::../../opt/ruby-master-count-alone/bin/ruby --yjit"] ["../../src/ruby-count-alone/benchmark/array_count.yml", "../real-callers/array_count_real_callers.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  1:10  up 28 days, 23:23, 24 users, load averages: 1.45 2.10 2.76
  1:11  up 28 days, 23:24, 24 users, load averages: 3.63 2.42 2.80
  1:14  up 28 days, 23:27, 24 users, load averages: 1.77 2.28 2.69
  1:15  up 28 days, 23:29, 24 users, load averages: 2.91 2.41 2.68
  1:17  up 28 days, 23:30, 24 users, load averages: 1.39 2.01 2.49

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| array_count_block | 15.2k | 13.7k | 0.90x | 0.89-1.27 |
| array_count_block_small | 13.072M | 5.181M | 0.40x | 0.37-0.41 |
| array_count_obj | 163.5k | 162.5k | 0.99x | 0.93-1.01 |
| array_count_small | 105.264M | 20.202M | 0.19x | 0.19-0.21 |
| actionview_template_count_gt_1 | 416.0k | 460.4k | 1.11x | 1.04-1.19 |
| journey_route_score | 1.982M | 2.216M | 1.12x | 1.09-1.15 |
| discourse_reviewable_score_pending_count | 857.9k | 1.410M | 1.64x | 1.43-1.75 |

raw i/s per run:
  array_count_block master: 15.2k 15.2k 15.3k 15.4k 10.8k
  array_count_block patched: 13.8k 13.6k 13.7k 13.7k 13.7k
  array_count_block_small master: 13.333M 12.658M 13.072M 13.072M 13.423M
  array_count_block_small patched: 5.181M 5.181M 5.195M 5.168M 5.013M
  array_count_obj master: 163.5k 163.1k 163.8k 164.0k 162.6k
  array_count_obj patched: 164.1k 162.5k 162.2k 165.2k 151.1k
  array_count_small master: 105.261M 105.264M 90.910M 105.264M 105.264M
  array_count_small patched: 21.505M 21.505M 18.868M 20.202M 20.000M
  actionview_template_count_gt_1 master: 384.8k 416.5k 416.6k 415.3k 416.0k
  actionview_template_count_gt_1 patched: 459.2k 461.0k 460.4k 433.4k 461.0k
  journey_route_score master: 1.982M 2.011M 2.024M 1.943M 1.926M
  journey_route_score patched: 2.221M 2.213M 2.222M 2.120M 2.216M
  discourse_reviewable_score_pending_count master: 860.6k 808.0k 835.9k 857.9k 858.3k
  discourse_reviewable_score_pending_count patched: 1.227M 1.417M 1.408M 1.416M 1.410M
