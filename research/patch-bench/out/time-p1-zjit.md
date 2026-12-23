# time-p1-zjit.md
executables: master::../../opt/ruby-master-fresh/bin/ruby --zjit ; patched::../../opt/ruby-master-p1-arycmp/bin/ruby --zjit
== 2026-12-22 23:22:31 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby --zjit", "patched::../../opt/ruby-master-p1-arycmp/bin/ruby --zjit"] ["../../src/ruby-p1-alone/benchmark/array_cmp.yml", "../real-callers/array_cmp_real_callers.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  23:25  up 28 days, 21:38, 24 users, load averages: 1.77 2.22 2.49
  23:27  up 28 days, 21:40, 24 users, load averages: 3.66 2.51 2.55
  23:30  up 28 days, 21:43, 24 users, load averages: 2.28 2.40 2.49
  23:33  up 28 days, 21:47, 24 users, load averages: 1.73 2.22 2.40
  23:35  up 28 days, 21:49, 24 users, load averages: 4.13 2.55 2.48

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| int | 12.465M | 83.940M | 6.73x | 6.60-8.45 |
| int_tie | 10.536M | 82.498M | 7.83x | 7.69-8.39 |
| string | 12.011M | 77.292M | 6.44x | 4.29-6.86 |
| float | 12.224M | 83.945M | 6.87x | 6.58-7.40 |
| mixed | 10.153M | 73.644M | 7.25x | 7.01-11.91 |
| symbol | 9.882M | 10.869M | 1.10x | 1.06-1.17 |
| long_int | 677.1k | 6.109M | 9.02x | 8.92-9.14 |
| long_int_then_symbol | 637.9k | 3.972M | 6.23x | 6.18-6.66 |
| sort_by_pair | 6.4k | 23.5k | 3.69x | 3.61-4.01 |
| sort_pairs | 6.6k | 27.1k | 4.14x | 4.11-4.42 |
| max_pair | 58.8k | 309.9k | 5.27x | 5.21-5.33 |
| gitlab_ci_group_sort_by_sortable_name | 3.2k | 4.7k | 1.47x | 1.46-1.59 |
| gitlab_ci_group_sort_presplit_keys | 7.0k | 23.0k | 3.30x | 2.90-3.43 |
| discourse_reactions_per_topic_page | 39.8k | 83.9k | 2.11x | 2.05-2.29 |
| forem_reaction_categories_per_feed | 71.9k | 106.2k | 1.48x | 1.46-1.57 |
| rails_server_timing_sort | 31.0k | 99.8k | 3.22x | 2.79-3.24 |
| actionview_find_best_rank | 3.968M | 22.968M | 5.79x | 4.77-6.04 |

raw i/s per run:
  int master: 12.465M 12.488M 12.438M 12.485M 11.770M
  int patched: 82.272M 83.831M 83.940M 85.773M 99.481M
  int_tie master: 9.898M 10.536M 10.545M 9.992M 10.609M
  int_tie patched: 83.051M 82.498M 82.670M 81.885M 81.532M
  string master: 12.111M 12.077M 11.265M 12.011M 11.938M
  string patched: 76.168M 77.571M 77.292M 77.567M 51.272M
  float master: 12.259M 11.555M 12.224M 12.041M 12.311M
  float patched: 84.010M 85.461M 83.945M 82.889M 81.034M
  mixed master: 10.153M 10.196M 10.159M 9.540M 9.856M
  mixed patched: 120.916M 71.502M 73.644M 71.064M 74.043M
  symbol master: 9.977M 9.934M 9.347M 9.882M 9.682M
  symbol patched: 10.869M 10.707M 10.909M 10.911M 10.305M
  long_int master: 677.1k 676.0k 669.0k 679.1k 677.9k
  long_int patched: 6.109M 6.029M 6.115M 6.114M 6.064M
  long_int_then_symbol master: 640.3k 637.9k 635.9k 596.8k 638.6k
  long_int_then_symbol patched: 3.957M 3.980M 3.929M 3.972M 3.980M
  sort_by_pair master: 5.9k 6.4k 6.4k 6.3k 6.4k
  sort_by_pair patched: 23.6k 23.5k 23.5k 22.6k 23.4k
  sort_pairs master: 6.6k 6.6k 6.2k 6.6k 6.1k
  sort_pairs patched: 27.1k 27.0k 27.2k 27.2k 27.1k
  max_pair master: 58.8k 58.4k 59.3k 59.1k 58.7k
  max_pair patched: 309.8k 311.7k 308.7k 309.9k 311.2k
  gitlab_ci_group_sort_by_sortable_name master: 3.2k 3.0k 3.2k 3.2k 3.2k
  gitlab_ci_group_sort_by_sortable_name patched: 4.7k 4.7k 4.7k 4.7k 4.7k
  gitlab_ci_group_sort_presplit_keys master: 6.8k 7.0k 7.0k 6.6k 7.0k
  gitlab_ci_group_sort_presplit_keys patched: 19.9k 23.0k 23.1k 22.8k 23.0k
  discourse_reactions_per_topic_page master: 37.9k 40.8k 36.7k 39.8k 40.6k
  discourse_reactions_per_topic_page patched: 83.9k 84.3k 84.1k 83.6k 83.3k
  forem_reaction_categories_per_feed master: 72.5k 68.4k 71.9k 72.5k 68.0k
  forem_reaction_categories_per_feed patched: 106.1k 106.0k 106.2k 106.9k 106.8k
  rails_server_timing_sort master: 31.1k 31.0k 30.9k 30.9k 31.2k
  rails_server_timing_sort patched: 100.1k 99.6k 100.0k 86.2k 99.8k
  actionview_find_best_rank master: 3.830M 3.842M 3.968M 3.973M 4.038M
  actionview_find_best_rank patched: 23.123M 21.818M 18.927M 23.259M 22.968M
