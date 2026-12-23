# review-libressl-bd.md
executables: master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-libressl ; patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-libressl ; master-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-libressl ; patched-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-libressl ; master-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-libressl ; patched-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-libressl
== 2026-12-23 13:27:13 -0800 ["master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-libressl", "patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-libressl", "master-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-libressl", "patched-yjit::../../opt/ruby-master-fresh/bin/ruby --yjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-libressl", "master-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-libressl", "patched-zjit::../../opt/ruby-master-fresh/bin/ruby --zjit -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-libressl"] ["../../patches/openssl-gem/1-hmac-oneshot.bench.yml", "../../patches/openssl-gem/1-hmac-oneshot.varied.bench.yml"] rounds=5 run_duration=1
5 benchmark-driver runs; medians of i/s
uptime before each run:
  quiet (< 3.0): 13:28  up 29 days, 11:41, 26 users, load averages: 1.55 2.59 3.71
  quiet (< 3.0): 13:30  up 29 days, 11:43, 26 users, load averages: 1.43 2.36 3.48
  quiet (< 5.0): 13:35  up 29 days, 11:48, 26 users, load averages: 3.93 3.52 3.70
  quiet (< 5.0): 14:13  up 29 days, 12:26, 26 users, load averages: 4.35 5.85 7.88
  quiet (< 5.0): 14:23  up 29 days, 12:36, 26 users, load averages: 4.82 5.50 6.69

| benchmark | master i/s | patched i/s | master-yjit i/s | patched-yjit i/s | master-zjit i/s | patched-zjit i/s | patched/master | master-yjit/master | patched-yjit/master | master-zjit/master | patched-zjit/master | range of patched/master over runs |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| hmac_hexdigest | 559.4k | 797.6k | 581.9k | 793.2k | 575.2k | 802.2k | 1.43x | 1.04x | 1.42x | 1.03x | 1.43x | 1.38-1.46 |
| hmac_digest | 570.3k | 806.5k | 578.7k | 801.8k | 577.7k | 803.0k | 1.41x | 1.01x | 1.41x | 1.01x | 1.41x | 1.32-1.46 |
| hmac_digest_digest_object | 606.4k | 863.1k | 612.8k | 867.0k | 617.6k | 853.5k | 1.42x | 1.01x | 1.43x | 1.02x | 1.41x | 1.39-1.47 |
| hmac_base64digest | 537.2k | 736.9k | 544.1k | 734.6k | 525.6k | 730.8k | 1.37x | 1.01x | 1.37x | 0.98x | 1.36x | 1.35-1.39 |
| hmac_keyed_dup_hexdigest | 809.8k | 813.0k | 816.0k | 801.0k | 818.7k | 809.3k | 1.00x | 1.01x | 0.99x | 1.01x | 1.00x | 0.99-1.08 |
| hmac_new_hexdigest | 581.8k | 580.6k | 558.6k | 571.1k | 574.4k | 569.8k | 1.00x | 0.96x | 0.98x | 0.99x | 0.98x | 0.92-1.03 |
| varied_rotate_only | 16.195M | 16.334M | 38.458M | 38.203M | 37.780M | 37.714M | 1.01x | 2.37x | 2.36x | 2.33x | 2.33x | 0.99-1.15 |
| varied_hexdigest | 542.3k | 760.2k | 555.4k | 768.3k | 550.8k | 775.6k | 1.40x | 1.02x | 1.42x | 1.02x | 1.43x | 1.28-1.50 |
| varied_digest | 550.0k | 767.3k | 555.6k | 777.5k | 548.3k | 777.7k | 1.40x | 1.01x | 1.41x | 1.00x | 1.41x | 1.39-1.40 |
| varied_new_hexdigest | 544.3k | 542.8k | 553.4k | 539.2k | 554.6k | 563.0k | 1.00x | 1.02x | 0.99x | 1.02x | 1.03x | 0.94-1.01 |

raw i/s per run:
  hmac_hexdigest master: 571.8k 533.4k 559.4k 578.8k 545.7k
  hmac_hexdigest patched: 802.8k 781.3k 807.2k 797.6k 769.3k
  hmac_hexdigest master-yjit: 577.6k 586.0k 581.9k 582.1k 513.1k
  hmac_hexdigest patched-yjit: 793.2k 791.6k 798.6k 793.7k 756.7k
  hmac_hexdigest master-zjit: 584.6k 575.2k 591.4k 553.7k 549.7k
  hmac_hexdigest patched-zjit: 780.5k 808.9k 809.3k 802.2k 767.4k
  hmac_digest master: 559.3k 587.4k 570.3k 576.1k 564.0k
  hmac_digest patched: 816.8k 774.7k 817.2k 806.5k 783.7k
  hmac_digest master-yjit: 578.7k 585.4k 587.3k 565.1k 521.1k
  hmac_digest patched-yjit: 801.9k 797.8k 810.7k 801.8k 771.0k
  hmac_digest master-zjit: 577.7k 590.5k 594.8k 530.1k 566.2k
  hmac_digest patched-zjit: 810.7k 816.4k 727.3k 803.0k 785.5k
  hmac_digest_digest_object master: 591.2k 612.6k 614.8k 606.4k 589.3k
  hmac_digest_digest_object patched: 871.3k 850.4k 878.5k 863.1k 850.5k
  hmac_digest_digest_object master-yjit: 612.8k 625.6k 626.3k 609.8k 593.5k
  hmac_digest_digest_object patched-yjit: 865.0k 874.2k 878.1k 867.0k 762.3k
  hmac_digest_digest_object master-zjit: 617.6k 624.7k 625.3k 574.2k 601.0k
  hmac_digest_digest_object patched-zjit: 851.0k 876.5k 825.7k 869.0k 853.5k
  hmac_base64digest master: 538.2k 533.8k 543.3k 537.2k 522.2k
  hmac_base64digest patched: 736.9k 740.4k 740.3k 726.8k 721.8k
  hmac_base64digest master-yjit: 544.1k 547.6k 546.6k 526.1k 459.5k
  hmac_base64digest patched-yjit: 734.6k 736.2k 740.5k 680.0k 710.6k
  hmac_base64digest master-zjit: 549.6k 553.1k 523.5k 525.6k 512.7k
  hmac_base64digest patched-zjit: 707.5k 735.4k 741.6k 730.8k 716.5k
  hmac_keyed_dup_hexdigest master: 823.7k 771.6k 832.4k 809.8k 788.6k
  hmac_keyed_dup_hexdigest patched: 813.0k 834.5k 834.2k 799.0k 798.7k
  hmac_keyed_dup_hexdigest master-yjit: 816.0k 820.2k 828.3k 812.1k 748.6k
  hmac_keyed_dup_hexdigest patched-yjit: 817.4k 823.6k 780.2k 762.5k 801.0k
  hmac_keyed_dup_hexdigest master-zjit: 785.0k 827.5k 826.6k 818.7k 803.5k
  hmac_keyed_dup_hexdigest patched-zjit: 818.3k 783.7k 822.5k 809.3k 798.9k
  hmac_new_hexdigest master: 581.8k 585.0k 585.5k 556.5k 566.9k
  hmac_new_hexdigest patched: 583.1k 586.1k 580.6k 574.0k 523.5k
  hmac_new_hexdigest master-yjit: 572.3k 586.8k 548.9k 527.8k 558.6k
  hmac_new_hexdigest patched-yjit: 545.1k 587.1k 571.1k 574.1k 531.4k
  hmac_new_hexdigest master-zjit: 579.1k 553.1k 574.4k 577.1k 559.8k
  hmac_new_hexdigest patched-zjit: 578.6k 585.7k 556.6k 569.8k 564.3k
  varied_rotate_only master: 16.284M 15.689M 16.556M 16.195M 14.213M
  varied_rotate_only patched: 16.334M 16.383M 16.384M 16.081M 16.304M
  varied_rotate_only master-yjit: 38.025M 38.458M 38.717M 38.047M 38.745M
  varied_rotate_only patched-yjit: 38.006M 38.203M 38.438M 31.797M 40.917M
  varied_rotate_only master-zjit: 33.661M 37.973M 41.517M 37.272M 37.780M
  varied_rotate_only patched-zjit: 38.141M 36.205M 37.714M 37.718M 35.958M
  varied_hexdigest master: 544.1k 514.1k 544.0k 542.3k 526.2k
  varied_hexdigest patched: 760.2k 768.7k 760.2k 692.5k 740.6k
  varied_hexdigest master-yjit: 557.4k 555.4k 561.5k 541.4k 494.9k
  varied_hexdigest patched-yjit: 768.3k 774.8k 770.4k 703.1k 701.9k
  varied_hexdigest master-zjit: 538.0k 574.1k 550.8k 560.5k 542.1k
  varied_hexdigest patched-zjit: 789.0k 792.7k 775.6k 713.1k 769.8k
  varied_digest master: 550.2k 555.6k 550.0k 547.0k 539.2k
  varied_digest patched: 767.3k 770.9k 771.3k 764.7k 751.1k
  varied_digest master-yjit: 555.6k 563.0k 562.1k 551.3k 508.8k
  varied_digest patched-yjit: 778.1k 784.4k 777.5k 773.5k 756.6k
  varied_digest master-zjit: 556.8k 564.1k 539.1k 533.2k 548.3k
  varied_digest patched-zjit: 777.7k 770.4k 795.9k 794.9k 768.4k
  varied_new_hexdigest master: 543.9k 557.8k 546.7k 544.3k 535.3k
  varied_new_hexdigest patched: 547.6k 552.7k 537.7k 542.8k 503.4k
  varied_new_hexdigest master-yjit: 553.4k 572.7k 553.6k 543.7k 513.5k
  varied_new_hexdigest patched-yjit: 544.7k 564.3k 520.5k 518.6k 539.2k
  varied_new_hexdigest master-zjit: 565.5k 554.6k 550.3k 563.9k 547.4k
  varied_new_hexdigest patched-zjit: 555.6k 575.9k 564.2k 563.0k 544.1k
