# review-ossl4-bd.md
executables: master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-ossl4 ; patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-ossl4 ; master-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-ossl4 ; patched-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-ossl4 ; master-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-ossl4 ; patched-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-ossl4
== 2026-12-23 12:11:14 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-ossl4", "patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-ossl4", "master-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-ossl4", "patched-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-ossl4", "master-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-ossl4", "patched-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-ossl4"] ["../../patches/openssl-gem/1-hmac-oneshot.bench.yml", "../../patches/openssl-gem/1-hmac-oneshot.varied.bench.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  quiet (< 5.0): 12:15  up 29 days, 10:28, 26 users, load averages: 4.00 5.61 8.95
  quiet (< 5.0): 12:20  up 29 days, 10:33, 26 users, load averages: 4.15 4.59 7.49
  quiet (< 5.0): 12:25  up 29 days, 10:38, 26 users, load averages: 3.79 4.49 6.61
  quiet (< 5.0): 12:30  up 29 days, 10:43, 26 users, load averages: 4.20 4.53 6.04
  quiet (< 3.0): 12:32  up 29 days, 10:45, 26 users, load averages: 2.07 3.59 5.41

| benchmark | master i/s | patched i/s | master-yjit i/s | patched-yjit i/s | master-zjit i/s | patched-zjit i/s | patched/master | master-yjit/master | patched-yjit/master | master-zjit/master | patched-zjit/master | range of patched/master over runs |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| hmac_hexdigest | 398.3k | 1.323M | 401.2k | 1.305M | 402.5k | 1.313M | 3.32x | 1.01x | 3.28x | 1.01x | 3.30x | 3.26-3.38 |
| hmac_digest | 395.3k | 1.318M | 402.7k | 1.333M | 400.1k | 1.306M | 3.33x | 1.02x | 3.37x | 1.01x | 3.30x | 3.27-3.49 |
| hmac_digest_digest_object | 403.4k | 1.411M | 412.4k | 1.400M | 407.9k | 1.397M | 3.50x | 1.02x | 3.47x | 1.01x | 3.46x | 3.36-3.66 |
| hmac_base64digest | 376.1k | 1.154M | 386.4k | 1.149M | 387.2k | 1.157M | 3.07x | 1.03x | 3.06x | 1.03x | 3.08x | 2.68-3.11 |
| hmac_keyed_dup_hexdigest | 813.2k | 819.1k | 813.6k | 816.9k | 820.0k | 819.2k | 1.01x | 1.00x | 1.00x | 1.01x | 1.01x | 0.97-1.02 |
| hmac_new_hexdigest | 402.2k | 397.8k | 396.9k | 396.2k | 395.2k | 395.8k | 0.99x | 0.99x | 0.98x | 0.98x | 0.98x | 0.98-1.02 |
| varied_rotate_only | 16.374M | 16.299M | 38.528M | 38.849M | 37.822M | 37.834M | 1.00x | 2.35x | 2.37x | 2.31x | 2.31x | 0.97-1.02 |
| varied_hexdigest | 370.1k | 1.173M | 377.9k | 1.209M | 384.1k | 1.239M | 3.17x | 1.02x | 3.27x | 1.04x | 3.35x | 3.11-3.47 |
| varied_digest | 371.5k | 1.172M | 387.0k | 1.230M | 382.4k | 1.239M | 3.16x | 1.04x | 3.31x | 1.03x | 3.34x | 3.06-3.33 |
| varied_new_hexdigest | 378.5k | 375.5k | 384.1k | 384.0k | 384.7k | 385.3k | 0.99x | 1.01x | 1.01x | 1.02x | 1.02x | 0.97-1.01 |

raw i/s per run:
  hmac_hexdigest master: 398.3k 396.5k 405.9k 399.8k 384.7k
  hmac_hexdigest patched: 1.312M 1.323M 1.323M 1.338M 1.301M
  hmac_hexdigest master-yjit: 402.9k 399.4k 409.5k 399.9k 401.2k
  hmac_hexdigest patched-yjit: 1.319M 1.303M 1.305M 1.298M 1.314M
  hmac_hexdigest master-zjit: 412.3k 407.1k 397.8k 402.5k 392.7k
  hmac_hexdigest patched-zjit: 1.329M 1.313M 1.313M 1.294M 1.299M
  hmac_digest master: 400.9k 399.8k 395.3k 380.0k 392.1k
  hmac_digest patched: 1.327M 1.306M 1.313M 1.327M 1.318M
  hmac_digest master-yjit: 402.7k 408.0k 406.7k 399.9k 399.2k
  hmac_digest patched-yjit: 1.333M 1.365M 1.341M 1.329M 1.332M
  hmac_digest master-zjit: 400.1k 403.1k 405.0k 397.4k 381.6k
  hmac_digest patched-zjit: 1.337M 1.348M 1.306M 1.275M 1.187M
  hmac_digest_digest_object master: 406.8k 407.6k 402.9k 390.7k 403.4k
  hmac_digest_digest_object patched: 1.407M 1.411M 1.440M 1.428M 1.354M
  hmac_digest_digest_object master-yjit: 414.4k 412.4k 412.1k 398.6k 412.8k
  hmac_digest_digest_object patched-yjit: 1.400M 1.416M 1.394M 1.418M 1.384M
  hmac_digest_digest_object master-zjit: 407.5k 420.3k 414.9k 400.6k 407.9k
  hmac_digest_digest_object patched-zjit: 1.385M 1.397M 1.416M 1.305M 1.403M
  hmac_base64digest master: 382.5k 376.1k 377.7k 373.5k 373.0k
  hmac_base64digest patched: 1.139M 1.169M 1.170M 1.154M 1.001M
  hmac_base64digest master-yjit: 387.8k 386.4k 388.3k 385.6k 379.0k
  hmac_base64digest patched-yjit: 1.157M 1.177M 1.141M 1.149M 1.111M
  hmac_base64digest master-zjit: 388.1k 387.2k 388.5k 382.9k 375.5k
  hmac_base64digest patched-zjit: 1.157M 1.160M 1.147M 1.186M 1.133M
  hmac_keyed_dup_hexdigest master: 813.2k 813.5k 826.4k 787.2k 804.2k
  hmac_keyed_dup_hexdigest patched: 830.9k 819.1k 828.5k 787.5k 780.8k
  hmac_keyed_dup_hexdigest master-yjit: 825.6k 815.8k 813.6k 794.9k 782.8k
  hmac_keyed_dup_hexdigest patched-yjit: 823.9k 816.9k 817.1k 787.1k 806.8k
  hmac_keyed_dup_hexdigest master-zjit: 820.0k 830.5k 825.3k 792.9k 808.8k
  hmac_keyed_dup_hexdigest patched-zjit: 824.6k 819.2k 832.3k 792.6k 816.8k
  hmac_new_hexdigest master: 403.9k 405.9k 402.2k 392.0k 387.0k
  hmac_new_hexdigest patched: 398.4k 397.8k 404.3k 390.2k 396.0k
  hmac_new_hexdigest master-yjit: 401.7k 404.6k 396.3k 385.0k 396.9k
  hmac_new_hexdigest patched-yjit: 406.4k 397.4k 396.2k 384.6k 394.7k
  hmac_new_hexdigest master-zjit: 395.2k 401.5k 403.9k 392.2k 388.5k
  hmac_new_hexdigest patched-zjit: 401.4k 381.5k 395.8k 396.3k 385.6k
  varied_rotate_only master: 16.227M 16.374M 16.562M 16.085M 16.398M
  varied_rotate_only patched: 16.299M 16.270M 16.313M 16.473M 15.984M
  varied_rotate_only master-yjit: 38.142M 38.419M 38.751M 38.528M 39.104M
  varied_rotate_only patched-yjit: 38.849M 39.083M 38.422M 39.179M 38.840M
  varied_rotate_only master-zjit: 37.822M 38.496M 37.958M 37.769M 37.676M
  varied_rotate_only patched-zjit: 37.834M 38.225M 37.723M 36.323M 37.965M
  varied_hexdigest master: 374.6k 374.6k 370.1k 366.7k 338.1k
  varied_hexdigest patched: 1.165M 1.190M 1.194M 1.161M 1.173M
  varied_hexdigest master-yjit: 389.0k 385.6k 377.9k 375.0k 360.5k
  varied_hexdigest patched-yjit: 1.210M 1.204M 1.229M 1.183M 1.209M
  varied_hexdigest master-zjit: 389.6k 390.4k 384.1k 379.4k 382.4k
  varied_hexdigest patched-zjit: 1.242M 1.258M 1.239M 1.226M 1.228M
  varied_digest master: 371.5k 374.1k 377.7k 349.4k 351.6k
  varied_digest patched: 1.135M 1.198M 1.193M 1.153M 1.172M
  varied_digest master-yjit: 388.4k 387.4k 387.0k 374.3k 357.4k
  varied_digest patched-yjit: 1.248M 1.239M 1.230M 1.196M 1.218M
  varied_digest master-zjit: 387.1k 390.5k 382.4k 379.6k 379.6k
  varied_digest patched-zjit: 1.260M 1.259M 1.239M 1.237M 1.185M
  varied_new_hexdigest master: 383.8k 378.4k 380.4k 376.6k 378.5k
  varied_new_hexdigest patched: 380.1k 375.5k 382.7k 365.3k 374.6k
  varied_new_hexdigest master-yjit: 384.1k 386.5k 384.2k 378.0k 340.3k
  varied_new_hexdigest patched-yjit: 390.2k 388.0k 384.0k 382.5k 376.3k
  varied_new_hexdigest master-zjit: 392.8k 391.9k 384.7k 378.7k 376.8k
  varied_new_hexdigest patched-zjit: 393.8k 389.6k 375.0k 383.9k 385.3k
