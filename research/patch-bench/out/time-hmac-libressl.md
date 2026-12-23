# time-hmac-libressl.md
executables: master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-libressl ; patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-libressl
== 2026-12-23 00:10:25 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-libressl", "patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-libressl"] ["../../patches/openssl-gem/1-hmac-oneshot.bench.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  0:11  up 28 days, 22:25, 24 users, load averages: 1.53 1.94 2.10
  0:14  up 28 days, 22:27, 24 users, load averages: 1.98 2.16 2.19
  0:15  up 28 days, 22:29, 24 users, load averages: 1.44 1.90 2.08
  0:18  up 28 days, 22:31, 24 users, load averages: 1.39 1.95 2.08
  0:20  up 28 days, 22:33, 24 users, load averages: 3.59 2.39 2.23

| benchmark | master i/s | patched i/s | patched/master | range of patched/master over runs |
|---|---:|---:|---:|---|
| hmac_hexdigest | 575.2k | 791.2k | 1.38x | 1.31-1.41 |
| hmac_digest | 543.4k | 809.9k | 1.49x | 1.39-1.51 |
| hmac_digest_digest_object | 602.1k | 867.3k | 1.44x | 1.34-1.49 |
| hmac_base64digest | 535.1k | 736.2k | 1.38x | 1.25-1.39 |
| hmac_keyed_dup_hexdigest | 810.4k | 819.3k | 1.01x | 0.92-1.07 |
| hmac_new_hexdigest | 578.0k | 581.0k | 1.01x | 1.00-1.08 |

raw i/s per run:
  hmac_hexdigest master: 576.5k 575.2k 568.0k 575.3k 559.0k
  hmac_hexdigest patched: 791.2k 753.6k 802.0k 800.9k 787.8k
  hmac_digest master: 541.7k 579.7k 543.4k 536.1k 576.7k
  hmac_digest patched: 774.9k 811.4k 810.7k 809.9k 799.2k
  hmac_digest_digest_object master: 602.1k 600.8k 580.8k 608.9k 607.8k
  hmac_digest_digest_object patched: 867.8k 867.3k 864.6k 873.1k 814.2k
  hmac_base64digest master: 533.3k 536.5k 535.1k 539.1k 534.2k
  hmac_base64digest patched: 736.2k 673.2k 734.8k 739.1k 740.8k
  hmac_keyed_dup_hexdigest master: 825.1k 810.4k 808.4k 767.5k 811.2k
  hmac_keyed_dup_hexdigest patched: 756.1k 819.3k 764.8k 821.0k 821.4k
  hmac_new_hexdigest master: 570.3k 579.3k 578.0k 580.1k 538.3k
  hmac_new_hexdigest patched: 582.8k 577.1k 578.6k 581.0k 581.2k
