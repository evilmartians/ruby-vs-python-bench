# time-pidigits.md
executables: master::../../opt/ruby-master-fresh/bin/ruby ; patched::../../opt/ruby-master-gmpconv/bin/ruby
== 2026-12-22 23:47:56 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby", "patched::../../opt/ruby-master-gmpconv/bin/ruby"] ["../../patches/ruby/5-bignum-gmp-limb-copy.pidigits.yml"] rounds=5 run_duration=2
5 benchmark-driver runs; medians of i/s
uptime before each run:
  23:49  up 28 days, 22:03, 24 users, load averages: 2.03 2.18 2.20
  23:51  up 28 days, 22:04, 24 users, load averages: 1.56 2.03 2.14
  23:53  up 28 days, 22:07, 24 users, load averages: 2.15 2.31 2.25
  23:55  up 28 days, 22:08, 24 users, load averages: 1.75 2.04 2.14
  23:57  up 28 days, 22:11, 24 users, load averages: 2.13 2.19 2.20

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| pidigits_10000 | 0.09 | 0.22 | 2.37x | 2.36-2.40 |

raw i/s per run:
  pidigits_10000 master: 0.09 0.09 0.09 0.09 0.09
  pidigits_10000 patched: 0.22 0.22 0.22 0.22 0.22
