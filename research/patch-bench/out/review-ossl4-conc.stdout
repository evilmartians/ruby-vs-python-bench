# review-ossl4-conc.md

executables: master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base-ossl4 ; patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched-ossl4
5 rounds of 3 s per configuration, method hexdigest; medians of signatures/s
uptime before each round:
  12:37  up 29 days, 10:50, 26 users, load averages: 3.84 4.70 5.48
  12:40  up 29 days, 10:53, 26 users, load averages: 5.07 4.41 5.20
  12:46  up 29 days, 10:59, 26 users, load averages: 3.57 7.26 7.03
  12:53  up 29 days, 11:07, 26 users, load averages: 4.52 9.88 9.30
  12:58  up 29 days, 11:11, 26 users, load averages: 1.89 5.76 7.64

| mode | workers | master sigs/s | patched sigs/s | patched/master | master scaling vs 1 | patched scaling vs 1 |
|---|---:|---:|---:|---:|---:|---:|
| ractors | 1 | 372k | 1164k | 3.13x | 1.00x | 1.00x |
| ractors | 4 | 1101k | 3824k | 3.47x | 2.96x | 3.28x |
| ractors | 8 | 1580k | 4359k | 2.76x | 4.25x | 3.74x |
| processes | 1 | 354k | 1175k | 3.31x | 1.00x | 1.00x |
| processes | 4 | 1436k | 4534k | 3.16x | 4.05x | 3.86x |
| processes | 8 | 2275k | 7656k | 3.37x | 6.42x | 6.52x |

raw signatures/s per round:
  ractors 1 master: 372k 120k 366k 372k 377k
  ractors 1 patched: 1188k 381k 1173k 1143k 1164k
  ractors 4 master: 1137k 354k 1101k 1054k 1106k
  ractors 4 patched: 3832k 1135k 3824k 3800k 3950k
  ractors 8 master: 1661k 576k 1576k 1580k 1698k
  ractors 8 patched: 4493k 2069k 4359k 3652k 4534k
  processes 1 master: 373k 82k 348k 356k 354k
  processes 1 patched: 1185k 246k 1175k 1147k 1181k
  processes 4 master: 1404k 352k 1437k 1440k 1436k
  processes 4 patched: 4665k 2705k 4605k 4451k 4534k
  processes 8 master: 2311k 2215k 2275k 2252k 2341k
  processes 8 patched: 7715k 7656k 6968k 7030k 7842k
