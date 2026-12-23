# time-hmac-ossl365.md
executables: master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base ; patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched
== 2026-12-22 23:58:15 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base", "patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched"] ["../../patches/openssl-gem/1-hmac-oneshot.bench.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  23:59  up 28 days, 22:12, 24 users, load averages: 1.99 2.11 2.16
  0:02  up 28 days, 22:16, 24 users, load averages: 1.99 2.34 2.28
  0:06  up 28 days, 22:19, 24 users, load averages: 1.81 2.22 2.24
  0:07  up 28 days, 22:21, 24 users, load averages: 3.04 2.25 2.23
  0:10  up 28 days, 22:23, 24 users, load averages: 1.91 2.10 2.18

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| hmac_hexdigest | 302.4k | 1.019M | 3.37x | 3.14-3.69 |
| hmac_digest | 323.8k | 1.039M | 3.21x | 3.18-3.36 |
| hmac_digest_digest_object | 328.9k | 1.080M | 3.28x | 3.25-3.35 |
| hmac_base64digest | 305.9k | 926.6k | 3.03x | 2.98-3.21 |
| hmac_keyed_dup_hexdigest | 779.3k | 780.6k | 1.00x | 0.95-1.09 |
| hmac_new_hexdigest | 325.3k | 323.9k | 1.00x | 0.99-1.00 |

raw i/s per run:
  hmac_hexdigest master: 302.4k 297.5k 323.5k 277.1k 324.2k
  hmac_hexdigest patched: 1.019M 1.011M 1.017M 1.022M 1.020M
  hmac_digest master: 323.8k 325.1k 307.4k 324.2k 321.9k
  hmac_digest patched: 1.031M 1.044M 1.033M 1.054M 1.039M
  hmac_digest_digest_object master: 327.1k 331.0k 330.7k 328.6k 328.9k
  hmac_digest_digest_object patched: 1.096M 1.077M 1.076M 1.082M 1.080M
  hmac_base64digest master: 288.0k 305.9k 310.3k 312.7k 293.0k
  hmac_base64digest patched: 925.5k 918.3k 926.6k 931.2k 929.8k
  hmac_keyed_dup_hexdigest master: 779.3k 748.9k 784.7k 716.0k 783.7k
  hmac_keyed_dup_hexdigest patched: 780.6k 782.6k 745.6k 781.2k 780.1k
  hmac_new_hexdigest master: 324.1k 327.0k 326.4k 325.3k 325.0k
  hmac_new_hexdigest patched: 324.6k 324.5k 323.9k 321.3k 323.2k
