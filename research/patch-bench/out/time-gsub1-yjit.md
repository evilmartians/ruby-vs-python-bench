# time-gsub1-yjit.md
executables: master::../../opt/ruby-master-fresh/bin/ruby --yjit ; patched::../../opt/ruby-master-gsub-part1/bin/ruby --yjit
== 2026-12-23 02:40:34 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby --yjit", "patched::../../opt/ruby-master-gsub-part1/bin/ruby --yjit"] ["../../src/ruby-gsub-part1/benchmark/string_gsub.yml", "../real-callers/string_gsub_real_callers.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  2:42  up 29 days, 55 mins, 24 users, load averages: 1.89 2.47 3.27
  2:46  up 29 days, 59 mins, 24 users, load averages: 1.80 2.24 2.96
  2:50  up 29 days,  1:03, 24 users, load averages: 1.66 2.17 2.77
  2:54  up 29 days,  1:07, 24 users, load averages: 1.61 2.01 2.56
  2:56  up 29 days,  1:09, 24 users, load averages: 3.59 2.39 2.61

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| gsub_no_match_shared | 440.2k | 451.5k | 1.03x | 0.94-1.06 |
| sub_no_match_shared | 452.5k | 453.2k | 1.00x | 0.91-1.00 |
| escape | 3.3k | 3.3k | 1.01x | 0.95-1.05 |
| escape_bin | 5.9k | 5.9k | 1.00x | 0.99-1.08 |
| escape_utf8 | 3.3k | 3.3k | 1.00x | 0.94-1.05 |
| escape_utf8_bin | 6.4k | 6.4k | 1.00x | 0.91-1.07 |
| template_backref_short_lines | 16.4k | 21.2k | 1.29x | 1.20-1.31 |
| template_two_backrefs_short_lines | 11.9k | 16.0k | 1.34x | 1.20-1.41 |
| static_replacement_short_lines | 23.5k | 33.1k | 1.41x | 1.40-1.46 |
| strip_tags | 20.9k | 20.5k | 0.98x | 0.90-0.99 |
| mail_field_unfold_all_headers | 125.2k | 147.5k | 1.18x | 1.17-1.23 |
| mail_field_unfold_folded_only | 154.5k | 190.4k | 1.23x | 1.10-1.40 |
| date_parse_gsub_bang | 236.8k | 282.2k | 1.19x | 1.15-1.21 |
| inflector_underscore_gsub | 180.5k | 239.3k | 1.33x | 1.25-1.35 |
| simple_format_br | 666.3k | 714.2k | 1.07x | 1.07-1.14 |
| redmine_footnote_ref | 544.7k | 630.2k | 1.16x | 1.09-1.17 |
| rack_decode_www_form_component | 338.9k | 391.9k | 1.16x | 1.10-1.22 |

raw i/s per run:
  gsub_no_match_shared master: 429.0k 454.2k 451.7k 428.6k 440.2k
  gsub_no_match_shared patched: 452.9k 425.4k 451.3k 451.5k 451.7k
  sub_no_match_shared master: 451.0k 452.5k 451.7k 453.1k 455.0k
  sub_no_match_shared patched: 452.8k 453.8k 413.0k 453.4k 453.2k
  escape master: 3.2k 3.4k 3.3k 3.3k 3.3k
  escape patched: 3.3k 3.4k 3.4k 3.1k 3.1k
  escape_bin master: 5.9k 5.4k 5.9k 5.9k 5.9k
  escape_bin patched: 5.9k 5.9k 5.9k 5.9k 5.9k
  escape_utf8 master: 3.3k 3.3k 3.1k 3.3k 3.3k
  escape_utf8 patched: 3.1k 3.3k 3.3k 3.3k 3.3k
  escape_utf8_bin master: 6.4k 6.4k 6.4k 6.1k 6.0k
  escape_utf8_bin patched: 6.4k 5.9k 6.3k 6.4k 6.4k
  template_backref_short_lines master: 16.3k 16.4k 16.4k 16.2k 16.5k
  template_backref_short_lines patched: 21.2k 21.3k 19.7k 21.3k 21.1k
  template_two_backrefs_short_lines master: 11.3k 11.9k 11.9k 12.0k 12.0k
  template_two_backrefs_short_lines patched: 16.0k 15.9k 16.0k 16.0k 14.3k
  static_replacement_short_lines master: 23.5k 22.6k 23.5k 22.6k 23.7k
  static_replacement_short_lines patched: 33.1k 33.1k 33.0k 33.0k 33.3k
  strip_tags master: 20.9k 20.9k 20.9k 20.9k 21.1k
  strip_tags patched: 18.9k 20.7k 19.2k 20.5k 20.6k
  mail_field_unfold_all_headers master: 120.2k 126.5k 119.5k 126.5k 125.2k
  mail_field_unfold_all_headers patched: 147.0k 148.0k 147.2k 147.5k 147.7k
  mail_field_unfold_folded_only master: 155.7k 154.8k 154.5k 146.3k 135.5k
  mail_field_unfold_folded_only patched: 190.4k 169.7k 190.8k 190.5k 189.7k
  date_parse_gsub_bang master: 236.8k 234.5k 235.2k 237.1k 236.9k
  date_parse_gsub_bang patched: 282.2k 283.3k 271.6k 282.3k 280.6k
  inflector_underscore_gsub master: 177.7k 180.5k 179.2k 180.9k 181.4k
  inflector_underscore_gsub patched: 239.3k 239.4k 237.0k 239.4k 227.2k
  simple_format_br master: 666.3k 634.2k 666.7k 622.0k 668.1k
  simple_format_br patched: 717.7k 714.1k 714.2k 708.6k 714.3k
  redmine_footnote_ref master: 544.7k 549.0k 517.2k 547.0k 544.7k
  redmine_footnote_ref patched: 595.7k 630.2k 584.9k 630.3k 639.8k
  rack_decode_www_form_component master: 344.5k 338.9k 345.7k 338.3k 326.0k
  rack_decode_www_form_component patched: 391.9k 399.2k 389.3k 370.4k 397.5k
