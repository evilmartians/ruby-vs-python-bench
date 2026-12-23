# time-count-zjit.md
executables: master::../../opt/ruby-master-fresh/bin/ruby --zjit ; patched::../../opt/ruby-master-count-alone/bin/ruby --zjit
== 2026-12-23 01:17:44 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby --zjit", "patched::../../opt/ruby-master-count-alone/bin/ruby --zjit"] ["../../src/ruby-count-alone/benchmark/array_count.yml", "../real-callers/array_count_real_callers.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  1:19  up 28 days, 23:32, 24 users, load averages: 1.68 1.97 2.42
  1:21  up 28 days, 23:35, 24 users, load averages: 1.99 2.15 2.44
  1:23  up 28 days, 23:36, 24 users, load averages: 1.69 2.01 2.35
  1:26  up 28 days, 23:39, 24 users, load averages: 2.48 2.33 2.44
  1:27  up 28 days, 23:40, 24 users, load averages: 3.34 2.59 2.51

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| array_count_block | 14.9k | 32.3k | 2.16x | 1.28-2.19 |
| array_count_block_small | 11.173M | 4.545M | 0.41x | 0.37-0.42 |
| array_count_obj | 163.6k | 156.8k | 0.96x | 0.93-0.98 |
| array_count_small | 105.266M | 5.900M | 0.06x | 0.05-0.06 |
| actionview_template_count_gt_1 | 1.087M | 1.648M | 1.52x | 1.47-1.52 |
| journey_route_score | 3.856M | 4.876M | 1.26x | 1.15-1.49 |
| discourse_reviewable_score_pending_count | 1.231M | 3.437M | 2.79x | 2.78-2.81 |

raw i/s per run:
  array_count_block master: 14.9k 14.9k 12.2k 15.0k 15.1k
  array_count_block patched: 32.8k 32.5k 15.7k 32.1k 32.3k
  array_count_block_small master: 10.811M 11.236M 11.173M 10.989M 11.236M
  array_count_block_small patched: 4.484M 4.545M 4.577M 4.577M 4.158M
  array_count_obj master: 163.9k 162.7k 163.7k 163.1k 163.6k
  array_count_obj patched: 156.7k 151.9k 160.8k 156.8k 158.8k
  array_count_small master: 105.266M 117.645M 99.999M 99.999M 111.107M
  array_count_small patched: 6.024M 5.988M 5.510M 5.882M 5.900M
  actionview_template_count_gt_1 master: 1.086M 1.090M 1.087M 1.085M 1.088M
  actionview_template_count_gt_1 patched: 1.595M 1.652M 1.639M 1.652M 1.648M
  journey_route_score master: 3.467M 3.864M 3.868M 3.855M 3.856M
  journey_route_score patched: 5.167M 5.133M 4.466M 4.735M 4.876M
  discourse_reviewable_score_pending_count master: 1.231M 1.234M 1.230M 1.226M 1.233M
  discourse_reviewable_score_pending_count patched: 3.433M 3.440M 3.414M 3.447M 3.437M
