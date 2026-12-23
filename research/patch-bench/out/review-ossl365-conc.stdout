# review-ossl365-conc.md

executables: master::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem-master/lib -I../sessionsign/build/base ; patched::../../opt/ruby-master-fresh/bin/ruby -I../sessionsign/openssl-gem/lib -I../sessionsign/build/patched
5 rounds of 3 s per configuration, method hexdigest; medians of signatures/s
uptime before each round:
  13:16  up 29 days, 11:30, 26 users, load averages: 2.19 2.75 4.86
  13:19  up 29 days, 11:32, 26 users, load averages: 2.15 2.75 4.55
  13:21  up 29 days, 11:35, 26 users, load averages: 2.20 2.91 4.33
  13:24  up 29 days, 11:37, 26 users, load averages: 4.19 3.25 4.26
  13:26  up 29 days, 11:39, 26 users, load averages: 1.79 2.79 3.93

| mode | workers | master sigs/s | patched sigs/s | patched/master | master scaling vs 1 | patched scaling vs 1 |
|---|---:|---:|---:|---:|---:|---:|
| ractors | 1 | 312k | 963k | 3.08x | 1.00x | 1.00x |
| ractors | 4 | 541k | 1567k | 2.90x | 1.73x | 1.63x |
| ractors | 8 | 574k | 1387k | 2.42x | 1.84x | 1.44x |
| processes | 1 | 305k | 947k | 3.10x | 1.00x | 1.00x |
| processes | 4 | 1196k | 3705k | 3.10x | 3.92x | 3.91x |
| processes | 8 | 1970k | 6181k | 3.14x | 6.45x | 6.53x |

raw signatures/s per round:
  ractors 1 master: 319k 311k 312k 318k 304k
  ractors 1 patched: 964k 967k 946k 946k 963k
  ractors 4 master: 541k 540k 547k 542k 541k
  ractors 4 patched: 1579k 1567k 1552k 1571k 1525k
  ractors 8 master: 577k 570k 574k 577k 562k
  ractors 8 patched: 1389k 1387k 1358k 1390k 1384k
  processes 1 master: 296k 305k 309k 302k 311k
  processes 1 patched: 970k 965k 944k 942k 947k
  processes 4 master: 1196k 1198k 1127k 1204k 1169k
  processes 4 patched: 3621k 3721k 3705k 3630k 3720k
  processes 8 master: 1945k 1966k 2035k 1970k 2010k
  processes 8 patched: 6344k 6142k 6128k 6347k 6181k
