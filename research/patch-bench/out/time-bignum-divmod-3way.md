# time-bignum-divmod-3way.md
executables: master::../../opt/ruby-master-fresh/bin/ruby ; patched::../../opt/ruby-master-gmpconv/bin/ruby ; nogmp::../../opt/ruby-master-nogmp/bin/ruby
== 2026-12-23 03:11:49 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby", "patched::../../opt/ruby-master-gmpconv/bin/ruby", "nogmp::../../opt/ruby-master-nogmp/bin/ruby"] ["../../src/ruby-bignum-gmp/benchmark/bignum_gmp_divmod.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  3:14  up 29 days,  1:28, 24 users, load averages: 1.76 2.16 2.29
  3:19  up 29 days,  1:32, 24 users, load averages: 1.53 2.10 2.24
  3:23  up 29 days,  1:36, 24 users, load averages: 1.54 2.02 2.18
  3:27  up 29 days,  1:40, 24 users, load averages: 1.68 2.02 2.14
  4:33  up 29 days,  2:46, 24 users, load averages: 2.80 3.93 4.68

| benchmark | master i/s | patched i/s | nogmp i/s | patched/master | nogmp/master | range of patched/master over runs |
|---|---:|---:|---:|---:|---:|---|
| bignum_div_5000_by_5000 | 152.4k | 1.072M | 589.9k | 7.03x | 3.87x | 6.82-7.57 |
| bignum_divmod_5000_by_5000 | 152.1k | 1.034M | 589.6k | 6.80x | 3.88x | 6.66-7.16 |
| bignum_div_5000_by_4800 | 127.1k | 439.8k | 63.6k | 3.46x | 0.50x | 2.88-3.81 |
| bignum_div_100000_by_50000 | 1.5k | 1.7k | 23.52 | 1.17x | 0.02x | 1.14-1.19 |
| bignum_mul_1000_by_1000 | 393.8k | 1.042M | 126.6k | 2.65x | 0.32x | 2.44-2.75 |
| bignum_to_s_5000 | 35.8k | 37.9k | 5.9k | 1.06x | 0.17x | 0.99-1.12 |

raw i/s per run:
  bignum_div_5000_by_5000 master: 153.2k 152.7k 152.4k 141.6k 151.4k
  bignum_div_5000_by_5000 patched: 1.081M 1.075M 1.061M 1.072M 1.032M
  bignum_div_5000_by_5000 nogmp: 574.4k 589.9k 599.6k 589.1k 592.0k
  bignum_divmod_5000_by_5000 master: 152.1k 153.2k 143.8k 153.0k 151.6k
  bignum_divmod_5000_by_5000 patched: 1.038M 1.037M 1.029M 1.019M 1.034M
  bignum_divmod_5000_by_5000 nogmp: 587.9k 591.0k 587.8k 589.6k 591.4k
  bignum_div_5000_by_4800 master: 121.4k 115.6k 127.1k 128.4k 128.6k
  bignum_div_5000_by_4800 patched: 434.0k 440.5k 439.8k 441.3k 370.1k
  bignum_div_5000_by_4800 nogmp: 63.7k 63.6k 63.8k 61.5k 63.1k
  bignum_div_100000_by_50000 master: 1.5k 1.5k 1.4k 1.5k 1.5k
  bignum_div_100000_by_50000 patched: 1.7k 1.7k 1.7k 1.7k 1.7k
  bignum_div_100000_by_50000 nogmp: 23.51 23.48 23.52 23.53 23.52
  bignum_mul_1000_by_1000 master: 389.4k 393.8k 406.8k 405.8k 376.6k
  bignum_mul_1000_by_1000 patched: 1.042M 1.084M 1.076M 990.5k 1.001M
  bignum_mul_1000_by_1000 nogmp: 126.6k 124.3k 120.8k 126.9k 126.9k
  bignum_to_s_5000 master: 33.7k 35.8k 35.4k 35.9k 35.8k
  bignum_to_s_5000 patched: 37.9k 38.1k 38.4k 35.4k 36.3k
  bignum_to_s_5000 nogmp: 5.9k 5.9k 5.9k 5.9k 5.9k
