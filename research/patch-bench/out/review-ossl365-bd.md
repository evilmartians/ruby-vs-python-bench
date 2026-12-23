# review-ossl365-bd.md
executables: master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base ; patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched ; master-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base ; patched-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched ; master-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base ; patched-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched
== 2026-12-23 12:59:21 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base", "patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched", "master-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base", "patched-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched", "master-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base", "patched-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched"] ["../../patches/openssl-gem/1-hmac-oneshot.bench.yml", "../../patches/openssl-gem/1-hmac-oneshot.varied.bench.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  quiet (< 5.0): 13:05  up 29 days, 11:18, 26 users, load averages: 3.76 6.82 7.94
  quiet (< 3.0): 13:08  up 29 days, 11:22, 26 users, load averages: 1.88 4.63 6.78
  quiet (< 3.0): 13:10  up 29 days, 11:24, 26 users, load averages: 3.51 4.16 6.31
  quiet (< 3.0): 13:12  up 29 days, 11:26, 26 users, load averages: 1.52 3.20 5.66
  quiet (< 3.0): 13:14  up 29 days, 11:28, 26 users, load averages: 1.77 2.82 5.18

| benchmark | master i/s | patched i/s | master-yjit i/s | patched-yjit i/s | master-zjit i/s | patched-zjit i/s | patched/master | master-yjit/master | patched-yjit/master | master-zjit/master | patched-zjit/master | range of patched/master over runs |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| hmac_hexdigest | 310.6k | 1.022M | 318.4k | 1.017M | 316.4k | 995.0k | 3.29x | 1.03x | 3.27x | 1.02x | 3.20x | 2.78-3.49 |
| hmac_digest | 315.8k | 973.2k | 318.9k | 1.024M | 320.8k | 1.024M | 3.08x | 1.01x | 3.24x | 1.02x | 3.24x | 2.65-3.25 |
| hmac_digest_digest_object | 321.8k | 1.071M | 320.6k | 1.074M | 333.0k | 1.062M | 3.33x | 1.00x | 3.34x | 1.03x | 3.30x | 3.27-3.52 |
| hmac_base64digest | 297.5k | 922.3k | 303.8k | 916.3k | 294.9k | 900.6k | 3.10x | 1.02x | 3.08x | 0.99x | 3.03x | 2.95-3.19 |
| hmac_keyed_dup_hexdigest | 751.6k | 746.6k | 736.1k | 742.4k | 765.4k | 758.9k | 0.99x | 0.98x | 0.99x | 1.02x | 1.01x | 0.88-1.01 |
| hmac_new_hexdigest | 323.2k | 310.2k | 304.6k | 320.9k | 315.9k | 309.4k | 0.96x | 0.94x | 0.99x | 0.98x | 0.96x | 0.93-1.00 |
| varied_rotate_only | 16.016M | 16.188M | 37.522M | 33.552M | 36.778M | 37.669M | 1.01x | 2.34x | 2.09x | 2.30x | 2.35x | 0.92-1.02 |
| varied_hexdigest | 302.1k | 923.0k | 312.9k | 872.6k | 291.6k | 952.8k | 3.06x | 1.04x | 2.89x | 0.97x | 3.15x | 2.98-3.08 |
| varied_digest | 304.9k | 926.9k | 309.5k | 954.0k | 293.9k | 916.8k | 3.04x | 1.02x | 3.13x | 0.96x | 3.01x | 3.01-3.16 |
| varied_new_hexdigest | 291.7k | 302.3k | 308.9k | 296.4k | 299.5k | 310.9k | 1.04x | 1.06x | 1.02x | 1.03x | 1.07x | 1.00-1.07 |

raw i/s per run:
  hmac_hexdigest master: 313.4k 325.5k 299.2k 310.6k 299.7k
  hmac_hexdigest patched: 882.9k 1.022M 1.044M 864.0k 1.037M
  hmac_hexdigest master-yjit: 318.3k 326.5k 318.4k 311.2k 327.8k
  hmac_hexdigest patched-yjit: 992.8k 1.026M 1.017M 968.9k 1.021M
  hmac_hexdigest master-zjit: 316.4k 307.9k 327.5k 315.9k 328.6k
  hmac_hexdigest patched-zjit: 983.4k 1.002M 995.0k 973.6k 1.037M
  hmac_digest master: 315.8k 312.5k 323.9k 310.0k 320.1k
  hmac_digest patched: 1.001M 1.015M 881.8k 973.2k 847.4k
  hmac_digest master-yjit: 298.5k 318.9k 325.0k 297.8k 326.4k
  hmac_digest patched-yjit: 987.6k 1.041M 1.024M 971.8k 1.031M
  hmac_digest master-zjit: 303.2k 324.2k 320.8k 309.0k 329.6k
  hmac_digest patched-zjit: 1.004M 1.038M 1.046M 980.5k 1.024M
  hmac_digest_digest_object master: 321.8k 305.3k 327.6k 314.9k 330.8k
  hmac_digest_digest_object patched: 1.051M 1.076M 1.071M 1.049M 1.085M
  hmac_digest_digest_object master-yjit: 320.8k 331.9k 310.9k 315.9k 320.6k
  hmac_digest_digest_object patched-yjit: 933.8k 1.108M 1.091M 911.2k 1.074M
  hmac_digest_digest_object master-zjit: 320.0k 333.0k 335.6k 314.6k 333.4k
  hmac_digest_digest_object patched-zjit: 1.047M 1.105M 1.082M 1.022M 1.062M
  hmac_base64digest master: 297.5k 291.5k 312.3k 293.4k 310.4k
  hmac_base64digest patched: 891.6k 928.7k 922.3k 894.1k 943.5k
  hmac_base64digest master-yjit: 303.8k 298.9k 313.2k 296.9k 311.1k
  hmac_base64digest patched-yjit: 884.6k 924.1k 923.8k 895.3k 916.3k
  hmac_base64digest master-zjit: 283.9k 310.5k 294.9k 267.9k 312.3k
  hmac_base64digest patched-zjit: 898.6k 929.3k 935.9k 874.6k 900.6k
  hmac_keyed_dup_hexdigest master: 736.9k 751.6k 779.8k 742.3k 778.2k
  hmac_keyed_dup_hexdigest patched: 647.9k 728.0k 785.2k 746.6k 751.1k
  hmac_keyed_dup_hexdigest master-yjit: 644.7k 736.1k 778.6k 735.4k 766.5k
  hmac_keyed_dup_hexdigest patched-yjit: 728.9k 755.3k 742.4k 705.9k 746.4k
  hmac_keyed_dup_hexdigest master-zjit: 754.3k 765.4k 777.9k 734.3k 775.8k
  hmac_keyed_dup_hexdigest patched-zjit: 753.0k 758.9k 787.8k 730.4k 783.5k
  hmac_new_hexdigest master: 307.1k 324.5k 324.9k 309.2k 323.2k
  hmac_new_hexdigest patched: 299.0k 302.1k 320.8k 310.2k 311.3k
  hmac_new_hexdigest master-yjit: 283.1k 324.5k 304.6k 300.4k 321.9k
  hmac_new_hexdigest patched-yjit: 301.7k 320.9k 324.7k 305.7k 323.5k
  hmac_new_hexdigest master-zjit: 303.9k 315.9k 318.3k 308.4k 322.6k
  hmac_new_hexdigest patched-zjit: 304.6k 311.6k 309.4k 307.1k 325.4k
  varied_rotate_only master: 15.508M 15.941M 16.025M 16.016M 16.246M
  varied_rotate_only patched: 15.729M 16.188M 16.299M 14.777M 16.452M
  varied_rotate_only master-yjit: 37.191M 33.000M 38.006M 37.522M 38.316M
  varied_rotate_only patched-yjit: 33.552M 37.996M 32.289M 32.230M 34.150M
  varied_rotate_only master-zjit: 36.778M 36.449M 37.096M 37.066M 36.748M
  varied_rotate_only patched-zjit: 36.592M 37.702M 37.669M 36.865M 38.209M
  varied_hexdigest master: 286.5k 307.8k 302.1k 294.9k 305.2k
  varied_hexdigest patched: 875.5k 923.0k 929.2k 877.5k 928.5k
  varied_hexdigest master-yjit: 292.3k 316.4k 312.9k 173.3k 313.0k
  varied_hexdigest patched-yjit: 872.6k 836.5k 955.5k 560.5k 950.5k
  varied_hexdigest master-zjit: 278.6k 313.9k 291.6k 277.3k 303.3k
  varied_hexdigest patched-zjit: 908.3k 952.8k 963.2k 903.3k 972.7k
  varied_digest master: 289.8k 304.9k 309.1k 275.7k 306.5k
  varied_digest patched: 871.5k 926.9k 944.6k 872.0k 939.3k
  varied_digest master-yjit: 278.3k 313.2k 315.4k 294.6k 309.5k
  varied_digest patched-yjit: 901.7k 954.0k 961.4k 920.0k 966.3k
  varied_digest master-zjit: 293.9k 292.9k 310.7k 282.6k 317.8k
  varied_digest patched-zjit: 916.8k 936.1k 894.7k 924.2k 800.9k
  varied_new_hexdigest master: 277.2k 288.4k 291.7k 297.1k 304.6k
  varied_new_hexdigest patched: 287.3k 302.3k 312.4k 299.8k 305.5k
  varied_new_hexdigest master-yjit: 291.2k 308.9k 313.7k 305.8k 309.0k
  varied_new_hexdigest patched-yjit: 292.4k 296.4k 305.9k 296.1k 313.4k
  varied_new_hexdigest master-zjit: 287.8k 312.7k 299.5k 308.3k 297.6k
  varied_new_hexdigest patched-zjit: 297.9k 310.9k 313.5k 307.5k 311.0k
