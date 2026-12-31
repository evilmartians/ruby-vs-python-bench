# r9: why Pitchfork uses more memory on Ruby 4.1.0 than on 4.0.10

bench3 (performance-8x), Rails blog, Pitchfork 8 workers, `refork_after [50, 100, 1000]`, `Process.warmup` in
`after_mold_fork`, jemalloc unless noted. Load: whole.sh's mixed load run on the machine itself (`r8check.sh`).

| Log | What it tests | Worker private dirty after load |
|---|---|---|
| r8check.log | r8 repeated, 3 rounds | 4.0.10: 22 to 36 MB; 4.1.0: 58 to 63 MB |
| r8check2.log | glibc malloc; YJIT off | the gap stays in both |
| r8check3.log | molds skip `Process.warmup` | 4.0.10: 49 to 52 MB; 4.1.0: 48 to 51 MB |
| r8check4.log, r8check5.log | 4.1.0 with one warmup commit undone (mkvariants.py, buildv.sh) | `042e2bfd39` undone: 25 to 29 MB, total PSS 337 to 345 MB; unmodified: 51 to 60 MB, 523 to 632 MB |
| probe2.log, probe4.log | pagemap split into Ruby heap vs other memory (pagemap.rb) | probe2 ran in-worker snapshots that the next mold inherited, so its numbers are biased; probe4 reads from outside |

Cause: ruby/ruby 042e2bfd39 "Process.warmup: recompute allocatable_bytes" (Jean Boussier, 2026-08-24). Undoing
the other warmup commits (047fd5e8fb weak ISeq ancestors; builds for a8dd2e665e, 571c41d084 and 201dece9d7 were
made but not run) does not change the result. A snapshot taken right after a refork shows workers at 0 requests and
says nothing; read the request count in each process title.

Separately, cowgap.rb shows 4.1.0's sweep writing into free slots: one minor GC in a forked child copies 10.8 MB of
a gapped old heap on 4.1.0 against 0.7 MB on 4.0.10. Process.warmup's compaction removes most of those gaps, and
this effect does not explain the Pitchfork difference.
