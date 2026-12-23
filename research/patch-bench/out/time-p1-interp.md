# time-p1-interp.md
executables: master::../../opt/ruby-master-fresh/bin/ruby  ; patched::../../opt/ruby-master-p1-arycmp/bin/ruby 
== 2026-12-22 22:56:30 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby ", "patched::../../opt/ruby-master-p1-arycmp/bin/ruby "] ["../../src/ruby-p1-alone/benchmark/array_cmp.yml", "../real-callers/array_cmp_real_callers.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  22:58  up 28 days, 21:11, 24 users, load averages: 2.61 2.70 4.13
  23:00  up 28 days, 21:13, 24 users, load averages: 2.23 2.43 3.81
  23:02  up 28 days, 21:15, 24 users, load averages: 3.66 2.69 3.71
  23:05  up 28 days, 21:18, 24 users, load averages: 1.96 2.27 3.33
  23:08  up 28 days, 21:21, 24 users, load averages: 1.40 2.08 3.06

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| int | 12.240M | 84.230M | 6.88x | 6.72-7.40 |
| int_tie | 10.400M | 81.129M | 7.80x | 7.64-8.68 |
| string | 11.895M | 77.865M | 6.55x | 6.47-6.91 |
| float | 12.178M | 82.895M | 6.81x | 4.29-7.40 |
| mixed | 9.997M | 71.630M | 7.17x | 7.07-7.61 |
| symbol | 9.843M | 10.753M | 1.09x | 1.08-1.15 |
| long_int | 674.2k | 6.102M | 9.05x | 8.99-9.58 |
| long_int_then_symbol | 635.0k | 3.935M | 6.20x | 5.83-6.54 |
| sort_by_pair | 6.2k | 21.9k | 3.55x | 2.63-3.66 |
| sort_pairs | 6.5k | 27.3k | 4.17x | 4.15-4.20 |
| max_pair | 58.9k | 313.5k | 5.33x | 5.30-5.65 |
| gitlab_ci_group_sort_by_sortable_name | 2.9k | 4.1k | 1.41x | 1.30-1.66 |
| gitlab_ci_group_sort_presplit_keys | 6.9k | 23.0k | 3.36x | 3.31-3.64 |
| discourse_reactions_per_topic_page | 35.3k | 64.2k | 1.82x | 1.80-1.97 |
| forem_reaction_categories_per_feed | 58.3k | 78.4k | 1.34x | 1.26-1.38 |
| rails_server_timing_sort | 29.8k | 88.3k | 2.96x | 2.58-3.14 |
| actionview_find_best_rank | 2.957M | 7.879M | 2.66x | 2.37-2.69 |

raw i/s per run:
  int master: 11.385M 12.339M 12.336M 12.240M 11.275M
  int patched: 84.230M 82.910M 84.633M 84.506M 81.576M
  int_tie master: 10.400M 10.582M 9.759M 9.937M 10.514M
  int_tie patched: 80.787M 80.887M 84.670M 81.129M 81.211M
  string master: 11.976M 11.884M 11.088M 11.895M 11.921M
  string patched: 79.830M 77.865M 76.623M 76.936M 78.938M
  float master: 11.204M 12.104M 12.184M 12.178M 12.219M
  float patched: 82.895M 82.373M 83.263M 83.079M 52.363M
  mixed master: 10.047M 9.292M 9.997M 9.416M 10.008M
  mixed patched: 70.983M 70.084M 72.999M 71.630M 73.518M
  symbol master: 9.845M 9.845M 9.284M 9.843M 9.804M
  symbol patched: 10.754M 10.667M 10.670M 10.753M 10.755M
  long_int master: 644.1k 635.7k 676.4k 674.2k 678.4k
  long_int patched: 6.084M 6.092M 6.122M 6.109M 6.102M
  long_int_then_symbol master: 635.0k 601.6k 641.5k 644.0k 616.3k
  long_int_then_symbol patched: 3.913M 3.935M 3.972M 3.754M 3.967M
  sort_by_pair master: 6.0k 6.2k 6.2k 6.2k 6.2k
  sort_by_pair patched: 21.8k 21.9k 16.4k 22.0k 22.0k
  sort_pairs master: 6.5k 6.6k 6.5k 6.5k 6.6k
  sort_pairs patched: 27.1k 27.2k 27.3k 27.3k 27.3k
  max_pair master: 55.4k 56.7k 59.0k 58.9k 58.9k
  max_pair patched: 312.8k 313.5k 314.3k 313.8k 311.7k
  gitlab_ci_group_sort_by_sortable_name master: 2.5k 2.9k 2.9k 2.9k 2.9k
  gitlab_ci_group_sort_by_sortable_name patched: 4.1k 4.0k 4.1k 4.1k 3.7k
  gitlab_ci_group_sort_presplit_keys master: 6.9k 6.5k 7.0k 6.3k 6.9k
  gitlab_ci_group_sort_presplit_keys patched: 23.1k 22.6k 23.0k 23.1k 23.0k
  discourse_reactions_per_topic_page master: 35.3k 35.5k 32.7k 35.4k 35.3k
  discourse_reactions_per_topic_page patched: 63.8k 64.0k 64.4k 64.5k 64.2k
  forem_reaction_categories_per_feed master: 55.4k 58.3k 58.1k 58.3k 58.5k
  forem_reaction_categories_per_feed patched: 76.2k 78.7k 78.4k 78.6k 73.7k
  rails_server_timing_sort master: 29.8k 28.1k 29.9k 29.8k 29.8k
  rails_server_timing_sort patched: 88.3k 88.2k 88.3k 77.1k 88.3k
  actionview_find_best_rank master: 2.974M 2.957M 2.892M 2.937M 2.970M
  actionview_find_best_rank patched: 7.988M 7.895M 6.841M 7.879M 7.565M
