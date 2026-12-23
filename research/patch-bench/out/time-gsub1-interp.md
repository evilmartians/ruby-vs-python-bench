# time-gsub1-interp.md
executables: master::../../opt/ruby-master-fresh/bin/ruby  ; patched::../../opt/ruby-master-gsub-part1/bin/ruby 
== 2026-12-23 01:27:51 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby ", "patched::../../opt/ruby-master-gsub-part1/bin/ruby "] ["../../src/ruby-gsub-part1/benchmark/string_gsub.yml", "../real-callers/string_gsub_real_callers.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  1:29  up 28 days, 23:43, 24 users, load averages: 3.40 2.56 2.49
  2:31  up 29 days, 44 mins, 24 users, load averages: 2.52 3.72 4.36
  2:33  up 29 days, 47 mins, 24 users, load averages: 1.72 3.08 4.00
  2:37  up 29 days, 50 mins, 24 users, load averages: 2.08 2.57 3.56
  2:39  up 29 days, 53 mins, 24 users, load averages: 4.31 3.01 3.57

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| gsub_no_match_shared | 435.0k | 454.4k | 1.04x | 0.94-1.06 |
| sub_no_match_shared | 452.6k | 451.6k | 1.00x | 0.99-1.08 |
| escape | 3.3k | 3.1k | 0.95x | 0.89-1.02 |
| escape_bin | 5.9k | 5.8k | 1.00x | 0.94-1.02 |
| escape_utf8 | 3.3k | 3.3k | 1.00x | 0.95-1.05 |
| escape_utf8_bin | 6.1k | 6.4k | 1.05x | 0.95-1.10 |
| template_backref_short_lines | 16.1k | 20.7k | 1.28x | 1.24-1.42 |
| template_two_backrefs_short_lines | 11.8k | 14.8k | 1.25x | 1.23-1.34 |
| static_replacement_short_lines | 21.8k | 31.9k | 1.47x | 1.36-1.52 |
| strip_tags | 20.8k | 20.7k | 0.99x | 0.99-1.05 |
| mail_field_unfold_all_headers | 123.4k | 144.5k | 1.17x | 1.10-1.18 |
| mail_field_unfold_folded_only | 146.1k | 187.2k | 1.28x | 1.20-1.45 |
| date_parse_gsub_bang | 231.6k | 279.4k | 1.21x | 1.20-1.23 |
| inflector_underscore_gsub | 178.5k | 236.5k | 1.33x | 1.22-1.41 |
| simple_format_br | 665.8k | 715.2k | 1.07x | 1.03-1.13 |
| redmine_footnote_ref | 549.7k | 634.6k | 1.15x | 1.15-1.17 |
| rack_decode_www_form_component | 322.8k | 382.0k | 1.18x | 1.07-1.23 |

raw i/s per run:
  gsub_no_match_shared master: 455.8k 427.3k 454.3k 425.9k 435.0k
  gsub_no_match_shared patched: 455.0k 454.4k 425.8k 448.1k 454.7k
  sub_no_match_shared master: 421.0k 455.3k 452.6k 450.5k 457.4k
  sub_no_match_shared patched: 455.8k 451.6k 447.1k 450.6k 455.2k
  escape master: 3.4k 3.3k 3.4k 3.3k 3.3k
  escape patched: 3.4k 3.1k 3.3k 3.1k 2.9k
  escape_bin master: 5.9k 5.9k 5.9k 5.8k 5.8k
  escape_bin patched: 5.5k 5.9k 5.8k 5.8k 5.9k
  escape_utf8 master: 3.3k 3.1k 3.3k 3.3k 3.3k
  escape_utf8 patched: 3.3k 3.3k 3.1k 3.3k 3.3k
  escape_utf8_bin master: 6.4k 6.0k 6.4k 5.8k 6.1k
  escape_utf8_bin patched: 6.4k 6.4k 6.0k 6.4k 6.4k
  template_backref_short_lines master: 14.9k 16.2k 16.3k 16.1k 15.8k
  template_backref_short_lines patched: 21.2k 20.4k 21.1k 20.7k 19.6k
  template_two_backrefs_short_lines master: 11.8k 11.8k 11.8k 11.7k 11.8k
  template_two_backrefs_short_lines patched: 14.8k 14.5k 15.0k 15.7k 14.7k
  static_replacement_short_lines master: 23.4k 21.4k 21.0k 21.8k 23.1k
  static_replacement_short_lines patched: 32.0k 30.4k 31.9k 31.5k 32.1k
  strip_tags master: 19.9k 20.9k 20.8k 20.5k 20.8k
  strip_tags patched: 20.9k 20.7k 20.7k 20.3k 20.6k
  mail_field_unfold_all_headers master: 124.0k 123.1k 123.8k 123.4k 123.4k
  mail_field_unfold_all_headers patched: 145.5k 144.5k 143.5k 145.0k 135.4k
  mail_field_unfold_folded_only master: 154.9k 146.1k 141.3k 129.3k 152.5k
  mail_field_unfold_folded_only patched: 186.5k 188.0k 187.4k 187.2k 184.7k
  date_parse_gsub_bang master: 220.4k 232.1k 231.6k 231.2k 233.2k
  date_parse_gsub_bang patched: 272.1k 279.4k 279.8k 277.2k 279.5k
  inflector_underscore_gsub master: 179.4k 178.6k 178.5k 167.7k 169.1k
  inflector_underscore_gsub patched: 238.4k 217.4k 236.5k 236.6k 235.2k
  simple_format_br master: 665.8k 669.5k 625.4k 633.6k 669.0k
  simple_format_br patched: 688.3k 717.1k 704.7k 718.2k 715.2k
  redmine_footnote_ref master: 552.6k 546.5k 550.0k 546.9k 549.7k
  redmine_footnote_ref patched: 637.4k 641.2k 633.5k 629.2k 634.6k
  rack_decode_www_form_component master: 333.7k 316.9k 327.0k 322.8k 310.0k
  rack_decode_www_form_component patched: 386.1k 384.9k 351.4k 361.1k 382.0k
