# time-p1-yjit.md
executables: master::../../opt/ruby-master-fresh/bin/ruby --yjit ; patched::../../opt/ruby-master-p1-arycmp/bin/ruby --yjit
== 2026-12-22 23:09:00 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby --yjit", "patched::../../opt/ruby-master-p1-arycmp/bin/ruby --yjit"] ["../../src/ruby-p1-alone/benchmark/array_cmp.yml", "../real-callers/array_cmp_real_callers.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  23:10  up 28 days, 21:23, 24 users, load averages: 3.40 2.46 3.06
  23:13  up 28 days, 21:26, 24 users, load averages: 2.38 2.34 2.88
  23:16  up 28 days, 21:29, 24 users, load averages: 1.82 2.20 2.73
  23:18  up 28 days, 21:32, 24 users, load averages: 1.18 1.86 2.51
  23:21  up 28 days, 21:35, 24 users, load averages: 1.98 2.16 2.54

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| int | 12.386M | 85.144M | 6.87x | 6.76-7.40 |
| int_tie | 10.468M | 82.031M | 7.84x | 7.58-8.05 |
| string | 11.904M | 76.301M | 6.41x | 5.31-6.75 |
| float | 12.179M | 84.137M | 6.91x | 6.84-9.75 |
| mixed | 10.045M | 72.475M | 7.22x | 5.26-7.28 |
| symbol | 9.891M | 10.806M | 1.09x | 1.08-1.15 |
| long_int | 665.4k | 6.113M | 9.19x | 8.26-9.47 |
| long_int_then_symbol | 639.5k | 3.966M | 6.20x | 6.07-6.23 |
| sort_by_pair | 6.2k | 22.7k | 3.63x | 2.66-3.81 |
| sort_pairs | 6.5k | 27.2k | 4.16x | 4.14-4.19 |
| max_pair | 58.7k | 311.0k | 5.30x | 5.24-5.69 |
| gitlab_ci_group_sort_by_sortable_name | 3.0k | 4.7k | 1.54x | 1.47-1.59 |
| gitlab_ci_group_sort_presplit_keys | 7.0k | 22.9k | 3.29x | 2.71-3.56 |
| discourse_reactions_per_topic_page | 38.3k | 75.1k | 1.96x | 1.95-2.22 |
| forem_reaction_categories_per_feed | 67.7k | 93.4k | 1.38x | 1.20-1.44 |
| rails_server_timing_sort | 30.5k | 94.8k | 3.11x | 3.09-3.12 |
| actionview_find_best_rank | 3.388M | 11.414M | 3.37x | 2.62-3.57 |

raw i/s per run:
  int master: 12.386M 11.689M 12.434M 11.408M 12.596M
  int patched: 88.364M 83.621M 85.681M 84.435M 85.144M
  int_tie master: 10.475M 10.405M 10.438M 10.526M 10.468M
  int_tie patched: 84.342M 82.522M 79.139M 81.480M 82.031M
  string master: 11.985M 11.971M 11.424M 11.904M 11.308M
  string patched: 77.244M 77.804M 75.623M 63.258M 76.301M
  float master: 12.179M 12.214M 12.215M 11.408M 11.950M
  float patched: 83.396M 119.034M 83.581M 84.710M 84.137M
  mixed master: 10.042M 10.045M 10.034M 10.143M 10.128M
  mixed patched: 52.782M 73.145M 69.863M 73.659M 72.475M
  symbol master: 9.891M 9.903M 9.368M 9.891M 9.381M
  symbol patched: 10.790M 10.682M 10.806M 10.851M 10.822M
  long_int master: 678.3k 621.9k 665.4k 645.8k 675.6k
  long_int patched: 5.606M 5.653M 6.129M 6.113M 6.113M
  long_int_then_symbol master: 639.8k 638.7k 638.4k 639.6k 639.5k
  long_int_then_symbol patched: 3.975M 3.966M 3.979M 3.884M 3.960M
  sort_by_pair master: 6.0k 6.3k 6.2k 6.2k 6.3k
  sort_by_pair patched: 22.8k 22.9k 18.7k 22.7k 16.6k
  sort_pairs master: 6.6k 6.6k 6.5k 6.5k 6.5k
  sort_pairs patched: 27.2k 27.2k 27.2k 27.2k 27.2k
  max_pair master: 58.7k 56.7k 59.2k 54.5k 58.7k
  max_pair patched: 307.7k 311.0k 311.0k 310.6k 312.2k
  gitlab_ci_group_sort_by_sortable_name master: 3.2k 3.0k 3.0k 3.0k 3.2k
  gitlab_ci_group_sort_by_sortable_name patched: 4.7k 4.7k 4.6k 4.7k 4.7k
  gitlab_ci_group_sort_presplit_keys master: 7.0k 7.0k 6.4k 6.8k 7.0k
  gitlab_ci_group_sort_presplit_keys patched: 18.8k 22.9k 22.9k 22.9k 22.9k
  discourse_reactions_per_topic_page master: 38.6k 38.6k 36.9k 38.3k 33.7k
  discourse_reactions_per_topic_page patched: 75.1k 75.2k 74.7k 75.1k 74.8k
  forem_reaction_categories_per_feed master: 67.7k 66.2k 67.7k 68.1k 67.0k
  forem_reaction_categories_per_feed patched: 96.1k 79.7k 93.4k 89.7k 96.6k
  rails_server_timing_sort master: 30.5k 30.4k 30.5k 30.7k 30.6k
  rails_server_timing_sort patched: 95.1k 93.8k 94.5k 94.8k 95.5k
  actionview_find_best_rank master: 3.232M 3.411M 3.199M 3.388M 3.394M
  actionview_find_best_rank patched: 9.616M 11.561M 11.414M 11.419M 8.883M
