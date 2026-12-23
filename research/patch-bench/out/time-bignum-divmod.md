# time-bignum-divmod.md
executables: master::../../opt/ruby-master-fresh/bin/ruby ; patched::../../opt/ruby-master-gmpconv/bin/ruby
== 2026-12-22 23:37:22 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby", "patched::../../opt/ruby-master-gmpconv/bin/ruby"] ["../../src/ruby-bignum-gmp/benchmark/bignum_gmp_divmod.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  23:38  up 28 days, 21:52, 24 users, load averages: 1.45 1.91 2.22
  23:42  up 28 days, 21:55, 24 users, load averages: 1.69 1.91 2.17
  23:43  up 28 days, 21:57, 24 users, load averages: 3.60 2.30 2.28
  23:46  up 28 days, 21:59, 24 users, load averages: 1.72 2.00 2.15
  23:47  up 28 days, 22 hrs, 24 users, load averages: 2.71 2.11 2.17

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| bignum_div_5000_by_5000 | 150.5k | 1.065M | 7.07x | 6.94-7.32 |
| bignum_divmod_5000_by_5000 | 152.0k | 1.018M | 6.70x | 6.10-6.81 |
| bignum_div_5000_by_4800 | 128.0k | 441.1k | 3.45x | 2.82-3.52 |
| bignum_div_100000_by_50000 | 1.4k | 1.6k | 1.08x | 1.06-1.20 |
| bignum_mul_1000_by_1000 | 404.1k | 1.082M | 2.68x | 2.64-2.69 |
| bignum_to_s_5000 | 35.8k | 38.0k | 1.06x | 0.97-1.06 |

raw i/s per run:
  bignum_div_5000_by_5000 master: 150.5k 145.6k 151.4k 146.0k 153.1k
  bignum_div_5000_by_5000 patched: 1.067M 1.065M 1.051M 1.057M 1.073M
  bignum_divmod_5000_by_5000 master: 152.8k 152.0k 151.9k 151.8k 152.8k
  bignum_divmod_5000_by_5000 patched: 931.7k 1.018M 1.000M 1.034M 1.035M
  bignum_div_5000_by_4800 master: 128.0k 128.0k 126.0k 125.2k 128.7k
  bignum_div_5000_by_4800 patched: 361.1k 441.7k 437.2k 441.1k 443.1k
  bignum_div_100000_by_50000 master: 1.4k 1.4k 1.5k 1.4k 1.4k
  bignum_div_100000_by_50000 patched: 1.7k 1.6k 1.5k 1.6k 1.6k
  bignum_mul_1000_by_1000 master: 405.3k 403.5k 404.1k 405.2k 403.8k
  bignum_mul_1000_by_1000 patched: 1.069M 1.084M 1.082M 1.087M 1.081M
  bignum_to_s_5000 master: 35.9k 35.8k 35.6k 35.8k 35.7k
  bignum_to_s_5000 patched: 34.8k 38.1k 37.3k 38.1k 38.0k
