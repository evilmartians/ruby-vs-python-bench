# time-pidigits-3way.md
executables: master::../../opt/ruby-master-fresh/bin/ruby ; patched::../../opt/ruby-master-gmpconv/bin/ruby ; nogmp::../../opt/ruby-master-nogmp/bin/ruby
== 2026-12-23 04:34:34 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby", "patched::../../opt/ruby-master-gmpconv/bin/ruby", "nogmp::../../opt/ruby-master-nogmp/bin/ruby"] ["../../patches/ruby/5-bignum-gmp-limb-copy.pidigits.yml"] rounds=5 run_duration=2
5 benchmark-driver runs; medians of i/s
uptime before each run:
  4:41  up 29 days,  2:54, 24 users, load averages: 2.03 2.89 3.86
  4:44  up 29 days,  2:57, 24 users, load averages: 2.83 2.98 3.70
  4:47  up 29 days,  3:01, 24 users, load averages: 2.33 2.69 3.42
  4:49  up 29 days,  3:02, 24 users, load averages: 2.14 2.41 3.21
  4:52  up 29 days,  3:05, 24 users, load averages: 2.19 2.47 3.11

| benchmark | master i/s | patched i/s | nogmp i/s | patched/master | nogmp/master | range of patched/master over runs |
|---|---:|---:|---:|---:|---:|---|
| pidigits_10000 | 0.09 | 0.22 | 0.18 | 2.38x | 1.91x | 2.38-2.44 |

raw i/s per run:
  pidigits_10000 master: 0.09 0.09 0.09 0.09 0.09
  pidigits_10000 patched: 0.22 0.22 0.22 0.22 0.22
  pidigits_10000 nogmp: 0.18 0.18 0.18 0.17 0.18
