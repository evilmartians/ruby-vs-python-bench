# time-gsub1-zjit.md
executables: master::../../opt/ruby-master-fresh/bin/ruby --zjit ; patched::../../opt/ruby-master-gsub-part1/bin/ruby --zjit
== 2026-12-23 02:57:11 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby --zjit", "patched::../../opt/ruby-master-gsub-part1/bin/ruby --zjit"] ["../../src/ruby-gsub-part1/benchmark/string_gsub.yml", "../real-callers/string_gsub_real_callers.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  2:58  up 29 days,  1:11, 24 users, load averages: 1.47 2.00 2.42
  3:00  up 29 days,  1:14, 24 users, load averages: 2.68 2.17 2.41
  3:03  up 29 days,  1:16, 24 users, load averages: 1.63 1.90 2.27
  3:07  up 29 days,  1:20, 24 users, load averages: 1.98 2.26 2.35
  3:11  up 29 days,  1:24, 24 users, load averages: 1.66 2.24 2.33

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| gsub_no_match_shared | 454.0k | 448.7k | 0.99x | 0.88-1.02 |
| sub_no_match_shared | 453.5k | 453.2k | 1.00x | 0.98-1.00 |
| escape | 3.2k | 3.3k | 1.05x | 0.99-1.10 |
| escape_bin | 5.8k | 5.8k | 1.00x | 0.98-1.09 |
| escape_utf8 | 3.3k | 3.3k | 1.00x | 0.94-1.07 |
| escape_utf8_bin | 6.4k | 6.4k | 1.00x | 0.93-1.01 |
| template_backref_short_lines | 16.7k | 21.9k | 1.31x | 1.26-1.37 |
| template_two_backrefs_short_lines | 11.4k | 16.4k | 1.43x | 1.35-1.49 |
| static_replacement_short_lines | 24.5k | 34.5k | 1.41x | 1.30-1.43 |
| strip_tags | 20.6k | 20.4k | 0.99x | 0.93-0.99 |
| mail_field_unfold_all_headers | 129.0k | 159.1k | 1.23x | 1.13-1.27 |
| mail_field_unfold_folded_only | 158.9k | 194.9k | 1.23x | 1.14-1.23 |
| date_parse_gsub_bang | 240.2k | 289.8k | 1.21x | 1.19-1.27 |
| inflector_underscore_gsub | 180.1k | 252.2k | 1.40x | 1.31-1.49 |
| simple_format_br | 659.2k | 711.2k | 1.08x | 1.02-1.08 |
| redmine_footnote_ref | 545.8k | 600.3k | 1.10x | 1.05-1.15 |
| rack_decode_www_form_component | 350.6k | 403.4k | 1.15x | 1.11-1.25 |

raw i/s per run:
  gsub_no_match_shared master: 452.5k 454.0k 455.5k 456.5k 439.6k
  gsub_no_match_shared patched: 448.7k 451.3k 456.9k 403.0k 447.6k
  sub_no_match_shared master: 453.5k 452.3k 454.3k 452.4k 454.4k
  sub_no_match_shared patched: 453.2k 454.1k 443.1k 452.1k 453.3k
  escape master: 3.1k 3.2k 3.4k 3.3k 3.1k
  escape patched: 3.3k 3.4k 3.3k 3.3k 3.4k
  escape_bin master: 5.8k 5.9k 5.9k 5.4k 5.7k
  escape_bin patched: 5.9k 5.8k 5.9k 5.8k 5.8k
  escape_utf8 master: 3.3k 3.3k 3.0k 3.3k 3.1k
  escape_utf8 patched: 3.1k 3.1k 3.3k 3.3k 3.3k
  escape_utf8_bin master: 6.4k 6.4k 6.3k 6.4k 6.4k
  escape_utf8_bin patched: 6.2k 5.9k 6.4k 6.4k 6.4k
  template_backref_short_lines master: 16.8k 16.6k 16.8k 15.9k 16.7k
  template_backref_short_lines patched: 21.9k 21.9k 22.0k 21.8k 21.0k
  template_two_backrefs_short_lines master: 11.4k 11.4k 11.0k 12.2k 11.4k
  template_two_backrefs_short_lines patched: 16.4k 16.4k 16.3k 16.4k 16.2k
  static_replacement_short_lines master: 24.4k 24.5k 24.6k 24.5k 24.6k
  static_replacement_short_lines patched: 34.9k 33.4k 34.7k 31.9k 34.5k
  strip_tags master: 20.7k 20.6k 20.6k 20.6k 20.7k
  strip_tags patched: 20.3k 20.4k 20.5k 20.5k 19.3k
  mail_field_unfold_all_headers master: 129.0k 134.1k 126.3k 134.2k 127.1k
  mail_field_unfold_all_headers patched: 145.4k 151.3k 161.0k 159.1k 159.2k
  mail_field_unfold_folded_only master: 159.2k 158.5k 160.9k 158.9k 158.8k
  mail_field_unfold_folded_only patched: 193.8k 195.3k 195.3k 181.2k 194.9k
  date_parse_gsub_bang master: 240.2k 226.3k 241.2k 240.9k 239.9k
  date_parse_gsub_bang patched: 289.8k 287.7k 288.2k 290.6k 290.2k
  inflector_underscore_gsub master: 188.0k 169.3k 180.1k 188.7k 175.0k
  inflector_underscore_gsub patched: 247.0k 252.3k 255.2k 252.2k 251.7k
  simple_format_br master: 659.2k 657.3k 669.8k 649.8k 668.3k
  simple_format_br patched: 711.2k 711.2k 711.8k 665.9k 713.0k
  redmine_footnote_ref master: 545.2k 548.1k 545.0k 547.0k 545.8k
  redmine_footnote_ref patched: 626.1k 575.2k 596.6k 626.6k 600.3k
  rack_decode_www_form_component master: 323.6k 350.9k 350.6k 350.2k 352.1k
  rack_decode_www_form_component patched: 403.0k 403.5k 403.4k 404.4k 391.6k
