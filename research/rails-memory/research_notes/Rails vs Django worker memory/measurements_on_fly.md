# Where the memory of a Rails worker and a Django worker goes (direct measurement on the Fly bench machine)

Machine: Fly app `ruby-pgo-bench-4aa049`, machine `8d2d27bee09938` (performance-8x, AMD EPYC, 16 GB, Debian trixie, glibc). Measured 2026-12-27 05:28 to 06:12 UTC. Ruby 4.1.0 `o3` build (`/data/r41/opt/o3`, statically linked: there is no libruby.so, the 84 MB `bin/ruby` holds the VM), Rails 8.1.4.1, Puma 8.2.1, YJIT on through Rails' default. Python 3.15.3 built PGO+LTO (static libpython), Django 6.1.4, gunicorn 27.0.1. Both apps use SQLite with `mmap_size=128 MB` and `cache_size=2000`.

**How the numbers were taken (applies to every section below).**
- Harness: `/data/fw/memprobe/mp.sh` (local copy `/private/tmp/claude-501/s/910954768560/scratchpad/memprobe/mp.sh`) calls the existing `fw.sh serve <config>` with `CPUS=0-3`, waits 3 s, records the worker's `/proc/<pid>/smaps_rollup`, then runs `wrk -t2 -c8 -d30s` with `load.lua` `MIX=mix` (60/25/10/5 index/show/api/post, CSRF token and cookie from `fw.sh tokens`) pinned to CPUs 6-7, sleeps 5 s, and records the rollup again plus a full classification of `/proc/<pid>/smaps`.
- Single-worker shape: `rails-o3-1x3` (Puma cluster, 1 worker, 3 threads; Puma does not preload with one worker, so the worker loads the whole app itself and all its memory is private) and `django-sync-1` (gunicorn, 1 sync worker, no preload). Eight-worker shape: `rails-o3-8x3` (Puma preloads when workers > 1, `puma-8.2.1/lib/puma/configuration.rb:518`) and `django-sync-8`, with `wrk -c32`.
- smaps classifier: `/data/fw/memprobe/smaps.py`. glibc thread arenas are recognised as anonymous VMAs that tile a 64 MB-aligned window ending in a `---p` reservation; executable anonymous VMAs are the YJIT code region; "anon other" holds Ruby GC heap pages (64 KB mmaps), glibc mmapped chunks and, for Python, pymalloc's 1 MiB arenas.
- In-process probes with no change to either app: Ruby `RUBYOPT=-r/data/fw/memprobe/probe.rb` installs a `SIGURG` handler (Puma owns `SIGPWR` as its SIGINFO thread dump, so the first attempt with PWR printed thread backtraces instead) that writes GC.stat, GC.stat_heap, ObjectSpace counts, RubyVM::YJIT.runtime_stats and glibc `malloc_stats()` (through Fiddle) to `/data/fw/memprobe/out/`. It also does `GC.start`, `GC.compact`, `malloc_trim(0)`, `Process.warmup`, `ObjectSpace.dump_all` and jemalloc `prof.dump` on request. With `MEMPROBE_NOYJIT=1` it turns `RubyVM::YJIT.enable` into a no-op, which is how YJIT was switched off (see experiment 1). Python: `GUNICORN_CMD_ARGS="-c /data/fw/memprobe/gconf.py"` adds a `post_worker_init` hook with the same `SIGURG` design (allocated blocks, gc objects, code objects, modules, tracemalloc, `sys._debugmallocstats()`, glibc `malloc_stats()`, SQLite `sqlite3_memory_used()`).
- Probe effect: a stats probe itself adds about 2.4 MB (Ruby) and 5 MB (Python) of RSS. Runs labelled `BOOTPROBE` ran one at boot, which inflates their "after load" figure by about 4-6 MB (Rails) and 4.5 MB (Django). The clean reference runs are `x-rails-gc`, `x-rails-dump`, `m1/m2-noyjit-60s`, `long-*`, `x-django-trim`, `long-django-sync-1` and the `w8-*` runs; the smaps snapshot is always taken before any probe of that phase.
- Raw data on the machine: `/data/fw/memprobe/log.txt` (every rollup and wrk RESULT line), `/data/fw/memprobe/out/*.smaps|*.txt|*.malloc|*.pymalloc|jeprof-*.txt`, `/data/fw/memprobe/layers.out`, `layers-py.out`, `layers2.out`. Local copies: `/private/tmp/claude-501/s/910954768560/scratchpad/res1`, `res2`, `res3` (scratch; the machine's `/data` volume is the durable copy).
- Installed for these runs, noted as requested: `libjemalloc2` 5.3.0-3 and `libjemalloc-dev` 5.3.0-3 (for `jeprof`) via apt on the bench machine.

## Do the headline numbers reproduce, and what shape do they come from?

### Takeaway
Yes. Django sync-8 workers measured 55-58 MB RSS / 40.7-41.6 MB PSS, the same as the whole-machine runs. A Rails 8x3 worker measured 125-136 MB RSS / 85-94 MB PSS after only about 2,300 requests per worker; the whole-machine figure of about 150 RSS / 110 PSS comes after about 12,500 requests per worker, and Rails worker memory keeps rising with requests served while Django's is flat after the first few thousand.

### Cited Findings
- `w8-django-sync-8` after 30 s at c=32 (12,944 requests, about 1,600 per worker): workers 55.2-57.8 MB RSS, 40.7-41.6 MB PSS, 38.5-39.6 MB USS; master 26.9 RSS / 16.3 PSS — [Source: /data/fw/memprobe/log.txt, run w8-django-sync-8](file:///data/fw/memprobe/log.txt)
- `w8-rails-8x3` after 30 s at c=32 (18,488 requests, about 2,300 per worker): workers 125.2-135.6 MB RSS, 84.8-93.8 PSS, 79.7-88.3 USS; master 89.5 RSS / 51.6 PSS — [Source: /data/fw/memprobe/log.txt, run w8-rails-8x3](file:///data/fw/memprobe/log.txt)
- The earlier whole-machine runs drive about 1,250 rps (Rails 8x3) and about 670 rps (Django sync-8) for 20 s warm-up + 30 s at c32 + 30 s at c64, which is roughly 12,500 requests per Rails worker and 6,700 per Django worker, before the 150/110 and 57/41 readings — [Source: research/frameworks/fly/results/whole.txt and fly/whole.sh](file:///Users/irinanazarova/Projects/ruby-vs-python-bench/research/frameworks/fly/results/whole.txt)
- Rails single worker grows with requests: 146.6 / 146.7 MB RSS after 5,400 / 5,916 requests (`x-rails-gc`, `x-rails-dump`), 166.5 MB after 23,162 requests (`long-base-1x3`, 120 s) — [Source: /data/fw/memprobe/log.txt](file:///data/fw/memprobe/log.txt)
- Django single worker does not: 62.5 MB RSS after 3,554 requests (`x-django-trim`), 63.4 MB after 13,203 requests (`long-django-sync-1`) — [Source: /data/fw/memprobe/log.txt](file:///data/fw/memprobe/log.txt)
- The Rails growth between 5.4k and 23k requests is Ruby heap and malloc, not JIT: GC heap pages 30.9 -> 40.2 MB, glibc thread arena RSS 35.3 -> 45.4 MB, YJIT code region 6.1 -> 6.3 MB, yjit_alloc_size 14.9 -> 15.3 MB, live slots 516k -> 569k — [Source: out/x-rails-gc-load.smaps, out/long-base-1x3-load.smaps and the matching ruby-*-load.txt probes](file:///data/fw/memprobe/out/)

### Inferences
- The "110 MB PSS vs 41 MB PSS" comparison mixes two effects: per-worker private memory (Rails 80-88 MB USS vs Django 38.5 MB USS at a few thousand requests) and sharing (Rails preloads, so about 42 MB of each worker's RSS is copy-on-write pages shared with the master and siblings; Django's sharing is almost only file-backed text and the SQLite mmap).
- Any Rails memory number needs the request count next to it. At equal wall time Rails also serves about 1.6-1.9x more requests than Django per worker in these runs, which makes the gap look bigger in a fixed-duration test.

### Gaps
- No run reproduced exactly 12,500 requests per worker in the 8x3 shape, so the 150/110 point is matched by interpolation between the 2.3k-request 8x3 run and the 23k-request single-worker run, not measured directly in this session.

## Per-process breakdown from /proc/<pid>/smaps

### Takeaway
A loaded Rails worker (146.6 MB RSS, clean run) is about 83 MB of glibc malloc memory (42 MB in the brk heap from boot, 35 MB in the worker threads' arena, about 6 MB of mmapped chunks), 31 MB of Ruby GC heap pages, 6 MB of YJIT machine code, 18 MB of mapped binaries and libraries and 8 MB of the SQLite file mmap. A loaded Django worker (62.5 MB RSS, clean run) is 29 MB of pymalloc arenas and mmaps, 12 MB of brk heap, 14 MB of mapped binaries and libraries and 7 MB of the SQLite mmap. Thread stacks are negligible in both.

### Cited Findings
- Rails `rails-o3-1x3`, clean run `x-rails-gc`, after 30 s (5,400 requests), MB: — [Source: /data/fw/memprobe/out/x-rails-gc-load.smaps](file:///data/fw/memprobe/out/x-rails-gc-load.smaps)

  | class | VMAs | Size | Rss | Pss | Private | Shared | Anonymous |
  |---|---|---|---|---|---|---|---|
  | [heap] brk (main malloc arena) | 2 | 50.8 | 42.1 | 40.9 | 39.8 | 2.4 | 42.1 |
  | anon other (GC heap pages + malloc mmap chunks) | 27 | 308.2 | 36.7 | 36.6 | 36.5 | 0.1 | 36.7 |
  | glibc thread arenas (64 MB heaps) | 16 | 512.0 | 35.3 | 35.3 | 35.3 | 0.0 | 35.3 |
  | SQLite db file mmap | 2 | 8.0 | 8.0 | 8.0 | 8.0 | 0.0 | 0 |
  | anon executable (YJIT code) | 1 | 6.0 | 6.0 | 6.0 | 6.0 | 0.0 | 6.0 |
  | ruby binary (static VM) | 5 | 9.3 | 6.0 | 3.2 | 0.4 | 5.6 | 0.2 |
  | Ruby C extensions (176 VMAs: gems + stdlib .so) | 176 | 6.7 | 4.8 | 4.6 | 4.5 | 0.4 | 0.4 |
  | libssl/libcrypto | 10 | 7.3 | 4.4 | 3.8 | 3.1 | 1.4 | 0.6 |
  | libc/ld/libm | 15 | 3.1 | 2.1 | 0.5 | 0.0 | 2.1 | 0 |
  | other system libs | 60 | 2.4 | 0.6 | 0.5 | 0.4 | 0.2 | 0.1 |
  | thread stacks (after guard page) | 42 | 37.1 | 0.3 | 0.3 | 0.2 | 0.1 | 0.3 |
  | ---p reservations/guards | 44 | 186.0 | 0 | 0 | 0 | 0 | 0 |
  | **TOTAL** | 406 | 1137.4 | **146.6** | **139.9** | 134.2 | 12.4 | 121.8 |

- Django `django-sync-1`, clean run `x-django-trim`, after 30 s (3,554 requests), MB: — [Source: /data/fw/memprobe/out/x-django-trim-load.smaps](file:///data/fw/memprobe/out/x-django-trim-load.smaps)

  | class | VMAs | Size | Rss | Pss | Private | Shared | Anonymous |
  |---|---|---|---|---|---|---|---|
  | anon other (pymalloc 1 MiB arenas + malloc mmap) | 24 | 30.7 | 29.1 | 28.0 | 27.0 | 2.1 | 29.1 |
  | [heap] brk (main malloc arena) | 2 | 12.7 | 12.4 | 12.0 | 11.6 | 0.7 | 12.4 |
  | SQLite db file mmap | 2 | 7.3 | 7.3 | 7.3 | 7.3 | 0 | 0 |
  | python binary (static libpython) | 5 | 6.1 | 4.5 | 2.0 | 0.3 | 4.2 | 0.8 |
  | libssl/libcrypto | 10 | 7.3 | 3.6 | 2.7 | 1.8 | 1.8 | 0.6 |
  | libc/ld/libm | 15 | 3.1 | 2.4 | 0.6 | 0.0 | 2.4 | 0 |
  | Python stdlib C extensions (lib-dynload) | 165 | 2.7 | 1.7 | 1.3 | 0.9 | 0.8 | 0.3 |
  | other system libs | 35 | 2.8 | 1.4 | 1.4 | 1.3 | 0.1 | 0.1 |
  | glibc thread arenas | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
  | **TOTAL** | 264 | 73.2 | **62.5** | **55.4** | 50.3 | 12.1 | 43.4 |

- The YJIT executable region is a single anonymous `r-xp` VMA (6.0-6.3 MB resident after load; 0.2 MB at boot) matching `code_region_size` 6.39 MB from `RubyVM::YJIT.runtime_stats` — [Source: out/x-rails-gc-load.smaps (`-v` VMA list) and ruby-*-load.txt](file:///data/fw/memprobe/out/)
- Rails worker at boot (before any request), `r1-base-1x3`: 94.7 MB RSS = brk 41.6, anon other 30.4 (GC pages 24.8), arenas 2.9, files 18.8, SQLite 0.5, JIT 0.2. Django worker at boot, `r1-django-sync-1`: 49.7 MB RSS = anon other 24.8, brk 10.8, files 13.6, SQLite 0.5 — [Source: out/r1-base-1x3-boot.smaps, out/r1-django-sync-1-boot.smaps](file:///data/fw/memprobe/out/)
- glibc `malloc_stats()` in the loaded Rails worker (`x-rails-gc`): system 99.2 MB, in use 85.9 MB across 11 arenas; arena 0 (main, brk) about 51-52 MB in use, the worker-thread arenas hold the rest; largest mmapped-chunk total 8.1 MB. With YJIT off at the same request count (`m1-noyjit-60s`): system 80.0 MB, in use 64.9 MB — [Source: out/ruby-*-x-rails-gc-load.malloc, out/ruby-*-m1-noyjit-60s-1x3-load.malloc](file:///data/fw/memprobe/out/)
- glibc `malloc_stats()` in the loaded Django worker (`long-django-sync-1`): system 16.3 MB, in use 16.0 MB, one arena; `sys._debugmallocstats()`: 31 pymalloc arenas x 1 MiB = 32.5 MB, 30.0 MB in allocated blocks, 0.7 MB in available blocks, 1.1 MB in unused pools — [Source: out/py-14901-long-django-sync-1-load.malloc and .pymalloc](file:///data/fw/memprobe/out/)
- Thread stacks: 42 VMAs with 37 MB of address space but 0.3 MB resident in Rails; the Django sync worker has only the main stack (0.1 MB) — [Source: same smaps files](file:///data/fw/memprobe/out/)
- glibc arena reservations are large in address space (16-18 x 64 MB = 512-576 MB of `Size` in Rails) but cost only what is touched; at boot 18 reservations held 2.9 MB RSS — [Source: out/r1-base-1x3-boot.smaps](file:///data/fw/memprobe/out/r1-base-1x3-boot.smaps)
- In the 8x3 shape the preloaded worker shares part of its boot heap with the master: worker [heap] 40.9 RSS of which 20.8 shared (PSS 22.5), GC-page mmaps 33.9 RSS of which 7.4 shared, the ruby binary 5.9 RSS almost all shared (PSS 0.7), SQLite mmap 4.1 RSS with PSS 0.9 (shared with 8 siblings); the thread arenas (34.9), YJIT code (6.3) and most GC pages (26.5) are private — [Source: out/w8-rails-8x3-load.smaps, out/w8-rails-8x3-master.smaps](file:///data/fw/memprobe/out/)
- Django sync-8 worker: pymalloc/anon 28.5 RSS (26.4 private), brk 12.1 (11.4 private), python binary 4.5 RSS / 0.7 PSS, SQLite 3.2 RSS / 1.0 PSS; total 57.3 RSS / 41.0 PSS / 38.5 USS — [Source: out/w8-django-sync-8-load.smaps](file:///data/fw/memprobe/out/w8-django-sync-8-load.smaps)

### Inferences
- Anonymous heap is 121.8 MB of the Rails worker's 146.6 and 43.4 MB of the Django worker's 62.5; the 78 MB difference in anonymous memory is nearly the whole 84 MB gap. File-backed mappings differ by about 4.5 MB (Ruby's larger static binary, 176 extension mappings, more of libssl touched), and those pages are shared between workers, so they nearly vanish from PSS in the 8-worker shape.
- The SQLite mmap (7-8 MB) is the same for both and is page cache shared by all workers of a server, so it inflates single-worker RSS and PSS equally and drops out of PSS as workers are added.
- Fragmentation in the sense of "malloc holds memory nobody uses" is about 13 MB in Rails (99.2 system minus 85.9 in use) and under 1 MB in Django's glibc heap plus about 2 MB of pymalloc slack.

### Gaps
- The classifier cannot separate Ruby's 64 KB GC heap page mmaps from glibc's mmapped chunks inside "anon other"; GC.stat's `heap_allocated_pages x 64 KB` (30.9 MB in `x-rails-gc`) was used for the split, leaving about 5.8 MB as mmapped malloc chunks (consistent with `malloc_stats` "max mmap bytes" 8.1 MB).

## Ruby internals inside a live Puma worker

### Takeaway
After load the worker holds about 41k ISeqs, 55.6k methods, 13.6k classes and modules (6.3k-12k including singleton classes), 2,277 loaded files and 0.5M live GC slots. ObjectSpace accounts for 52 MB (16 MB of slots plus 36 MB of malloc payloads), of which ISeqs are 20.7 MB. A jemalloc heap profile shows 75 MB of live malloc after load: 28 MB of ISeq bodies (22 MB loaded from bootsnap's binary ISeq cache, 6 MB compiled by Prism at runtime), 15 MB of YJIT metadata, 4.6 MB fstring/symbol set, 4 MB method entries, 1.2 MB OpenSSL, and the rest spread over VM tables.

### Cited Findings
- `GC.stat` in a loaded worker (`t2`/`r1-base-1x3`): heap_allocated_pages 500-533 (31-33 MB at 64 KB/page, confirmed by stat_heap: 2,047 32-byte slots per page), heap_live_slots 476k-501k, old_objects 340k, total_allocated_objects 32.6M over 5.3k requests, 168 minor and 4 major GCs — [Source: out/ruby-12309-r1-base-1x3-load.txt and the t2 probe output in the session log](file:///data/fw/memprobe/out/)
- Slot bytes by size pool after load (`r1-base-1x3`): 24.4 MB in occupied slots (live plus unswept garbage), 5.5 MB free; most slots are 40-byte (305k) and 64-byte (97k). After `GC.start` inside `dump_all`, live objects occupy 16.0 MB of slots — [Source: out/ruby-*-load.txt computed from GC.stat_heap; out/x-rails-dump.agg](file:///data/fw/memprobe/out/)
- `ObjectSpace.count_objects` after load: T_IMEMO 193,854, T_STRING 133,515, T_ARRAY 79,506, T_HASH 25,045, T_DATA 22,765, T_OBJECT 22,377, T_CLASS 12,050, T_MODULE 1,408, T_ICLASS 2,801. `count_imemo_objects`: iseq 40,946, ment (method entries) 51,556, callcache 58,430, cref 10,570, env 5,458 — [Source: t2 probe output, /data/fw/memprobe/out/ruby-12150-t2-rails-1x3-load.txt](file:///data/fw/memprobe/out/)
- `count_objects_size` TOTAL 61.7-63.4 MB, of which T_IMEMO 29.6-31.8 MB; `memsize_of_all` (non-internal objects only) 16.7-21.1 MB — [Source: out/ruby-12309-r1-base-1x3-boot.txt and -load.txt](file:///data/fw/memprobe/out/)
- Classes counted by `ObjectSpace.each_object(Module)`: 6,568 classes + 1,400 modules at boot; 12,162 + 1,409 after load with YJIT, 6,321 + 1,407 after a request-matched YJIT-off run. Methods defined 55,460-55,726; constants 8,901-9,093; `$LOADED_FEATURES` 2,277; threads 11 — [Source: out/ruby-*-boot.txt, -load.txt, ruby-*-m1-noyjit-60s-1x3-load.txt](file:///data/fw/memprobe/out/)
- `ObjectSpace.dump_all` after GC.start, aggregated by type (`agg_dump.py`): total memsize 52.0 MB in 307,573 objects (16.0 MB of slots). IMEMO/iseq 20.68 MB (n=40,947), STRING 5.43, IMEMO/ment 5.11, ARRAY 4.14, VM/concurrent_set 3.13 (3 objects: the fstring/symbol tables), CLASS 2.67, VM/cc_table 1.74, HASH 1.46, REGEXP 1.10, IMEMO/callcache 0.99, OBJECT 0.75, MODULE 0.62 — [Source: /data/fw/memprobe/out/x-rails-dump.agg](file:///data/fw/memprobe/out/x-rails-dump.agg)
- `RubyVM::YJIT.runtime_stats` after 5.3k requests: code_region_size 6.39 MB (inline 2.19 MB + outlined 2.30 MB), yjit_alloc_size 15.63 MB, compiled_iseq_count 3,068 of 40,957 live ISeqs, compiled_block_count 44,237, compiled_branch_count 74,449, live_page_count 390, code_gc_count 0. At boot: code region 0.23 MB, yjit_alloc 0.67 MB, 134 ISeqs compiled — [Source: out/ruby-12309-r1-base-1x3-boot.txt, -load.txt](file:///data/fw/memprobe/out/)
- `RubyVM.stat`: next_shape_id 3,095, constant_cache_invalidations 2,202 — [Source: t2 probe output](file:///data/fw/memprobe/out/)
- jemalloc heap profile (`LD_PRELOAD=libjemalloc.so.2 MALLOC_CONF=prof:true,lg_prof_sample:12`, dumped through `mallctl("prof.dump")`, read with `jeprof --text`): live malloc 56.2 MB at boot, 75.0 MB after load; delta 18.8 MB of which 15.0 MB is Rust allocation from `yjit::core::branch_stub_hit` / `gen_block_series`. Leaf split after load: `rb_gc_impl_malloc` 32.5, `calloc` 21.5, Rust alloc+realloc 15.6, `rb_gc_impl_realloc` 2.3, OpenSSL `CRYPTO_malloc` 1.2, `Init_sqlite3_native` 0.5 — [Source: /data/fw/memprobe/out/jeprof-boot.txt, jeprof-load.txt, jeprof-delta.txt](file:///data/fw/memprobe/out/)
- Cumulative attribution in the same profile: `rb_iseq_ibf_load_bytes` / `bs_fetch` (bootsnap's compile cache loading binary ISeqs) 22.1 MB, of which `rb_iseq_encoded_alloc` 9.6 MB, `ibf_load_object` 7.5 MB, `rb_iseq_constant_body_alloc` 4.4 MB; `pm_iseq_build` (Prism compiling code at runtime, e.g. templates and string evals) 6.2 MB; `rb_concurrent_set_find_or_insert` 4.6 MB; `rb_method_entry_make` / `rb_add_method` 4.0 MB; `rb_autoload_load` 21 MB inclusive (Zeitwerk/autoload-driven loading during eager load) — [Source: /data/fw/memprobe/out/jeprof-load-cum.txt](file:///data/fw/memprobe/out/)
- The profiled run itself is not a memory reference: profiling with 4 KB sampling doubled RSS (140 MB at boot, 255 MB after load) and cut throughput to 131 rps — [Source: /data/fw/memprobe/log.txt, run jeprof-1x3](file:///data/fw/memprobe/log.txt)
- Ruby-side SQLite memory could not be read: the precompiled `sqlite3-2.12.0-x86_64-linux-gnu` gem hides `sqlite3_memory_used` ("unknown symbol" from Fiddle) — [Source: out/ruby-*-m1-noyjit-60s-1x3-load.txt](file:///data/fw/memprobe/out/)

### Inferences
- Loaded code is the largest single block of the Ruby heap: about 28 MB of malloc'd ISeq bodies plus 1.25 MB of ISeq slots, 5 MB of method entries, 1.7 MB of call-cache tables and about 3 MB of class structures, so roughly 38-40 MB is code and its metadata (an estimate built from the jemalloc and dump_all figures; the two tools overlap but do not count identically).
- glibc reports 85.9 MB in use while jemalloc's sampled profile sees 75 MB live and ObjectSpace sees 36 MB of malloc payload plus YJIT's 15 MB. The 10 MB between glibc and jemalloc is consistent with per-chunk headers on hundreds of thousands of small allocations plus sampling error; the larger gap to ObjectSpace is VM data that `memsize_of` does not report (tables, Prism-built ISeqs counted only partly, C extensions). Treat ObjectSpace.memsize_of_all as a lower bound.
- The doubling of counted classes after load with YJIT (12k vs 6.3k with YJIT off at the same request count) points to singleton classes created per request and not yet collected; T_CLASS grows from 2.8 to 3.7 MB, so it is a small contributor.

### Gaps
- No per-gem attribution of malloc (jeprof caller addresses inside the gem `.so` files were not symbolized).
- ISeq memory was not split between Rails frameworks, other gems and the app.

## Python internals inside a live gunicorn worker

### Takeaway
After load the Django worker holds about 700 modules, 13.8k reachable code objects (6.2 MB by `sys.getsizeof`, 3.3 MB of bytecode), 17.3k functions, 2.8k classes, 80k GC-tracked objects and 276k allocated blocks. pymalloc holds 30 MB in 31 arenas, glibc malloc 16 MB, SQLite 0.9 MB. tracemalloc attributes about 19 MB to importlib (unmarshalling `.pyc` code and module data), 8.4 MB to Django's own frames, 4.9 MB to the stdlib.

### Cited Findings
- `long-django-sync-1` after 13,203 requests: `sys.getallocatedblocks()` 276,348; `len(gc.get_objects())` 80,247; top types dict 18,275, function 17,311, tuple 11,718, list 3,799, type 2,372, ModelState 2,214; 17,311 functions with 13,783 distinct code objects, `sys.getsizeof` sum 6.22 MB, `co_code` 3.32 MB; classes 2,824; `len(sys.modules)` 700; 1 thread; `sqlite3_memory_used` 0.86 MB (highwater 1.05 MB) — [Source: /data/fw/memprobe/out/py-14901-long-django-sync-1-load.txt](file:///data/fw/memprobe/out/)
- `sys._debugmallocstats()` same worker: 31 arenas allocated (highwater 31, none reclaimed) = 32.5 MB; 30.0 MB in allocated blocks; 0.72 MB available; 67 unused pools (1.1 MB); 0.09 MB pool headers; 0.17 MB quantization; 0.44 MB arena alignment — [Source: /data/fw/memprobe/out/py-14901-long-django-sync-1-load.pymalloc](file:///data/fw/memprobe/out/)
- glibc `malloc_stats()` same worker: system 16.3 MB, in use 16.0 MB, max mmap 2.7 MB — [Source: out/py-14901-long-django-sync-1-load.malloc](file:///data/fw/memprobe/out/)
- Jinja2 worker (`r1-djjinja-sync-1`, with boot probe): 326,492 blocks, 85,876 GC objects, 19,057 functions, 15,263 code objects (6.78 MB) — [Source: out/py-*-r1-djjinja-sync-1-load.txt](file:///data/fw/memprobe/out/)
- tracemalloc run (`PYTHONTRACEMALLOC=1`, one frame, labelled separately because tracing raised RSS to 129 MB and cut throughput to 31 rps): traced current 41.5 MB after load (39.8 at boot), tracemalloc's own overhead 20.6 MB. By first frame: `<frozen importlib._bootstrap_external>` 17.3 MB (142k blocks), `<frozen importlib._bootstrap>` 1.8 MB, django files 8.38 MB (6.84 at boot), stdlib 4.91 MB, gunicorn 0.73 MB, app 0.02 MB; the probe's own `gconf.py` frame 6.0 MB (excluded from the totals above) — [Source: out/py-*-r1-django-tracemalloc-load.txt, -boot.txt](file:///data/fw/memprobe/out/)
- Worker boot (no requests): 247,101 blocks, 64,797 GC objects, 17,277 functions, 13,786 code objects, 700 modules — [Source: out/py-13727-r1-django-sync-1-boot.txt](file:///data/fw/memprobe/out/)

### Inferences
- Python's loaded code costs about 19 MB of heap (importlib frames: code objects, their constants and names, module dicts) for 700 modules; Ruby's costs about 38-40 MB for 2,277 files (estimate, previous section). Per loaded file the two runtimes are of similar size (about 27 KB per Python module vs about 17 KB per Ruby file); the gap comes from how much code each framework loads.
- Requests add almost nothing to the Django heap after boot (allocated blocks 247k -> 276k; pymalloc stays at 31 arenas from 3.5k to 13k requests).

### Gaps
- tracemalloc with one frame attributes module-level allocations to the importing frame only for code objects; a multi-frame trace (`PYTHONTRACEMALLOC=25`) was not run.

## Controlled experiments (single worker, 30 s `MIX=mix` at c=8 unless stated)

### Takeaway
YJIT is the largest single switch: 28 MB at equal request counts (146.6/146.7 vs 118.6/117.9 MB RSS). Threads (1 vs 3), `MALLOC_ARENA_MAX=2`, jemalloc, GC heap tuning, `GC.compact` and the pgo-lto build each move the number by 0-6 MB, inside or near run-to-run noise. The rest of the gap is there at boot: a Rails worker starts at 95 MB, a Django worker at 50 MB, and `require "rails/all"` plus eager loading account for most of it.

### Cited Findings
- **Run-to-run noise:** Rails 1x3 with boot probe 151.0 / 154.3 MB RSS (r1/r2), clean 146.6 / 146.7; Django sync-1 with boot probe 67.0 / 66.8, clean 62.5 / 63.4 — [Source: /data/fw/memprobe/log.txt](file:///data/fw/memprobe/log.txt)
- **1. YJIT off vs on.** `RUBY_YJIT_ENABLE=0` does not turn YJIT off under Rails 8.1: `bin/rails runner` reported `YJIT enabled: true` with the variable unset, `=0` and `=1`, because `config.yjit` defaults to `!Rails.env.local?` (railties `application/configuration.rb:349`) and the `enable_yjit` initializer calls `RubyVM::YJIT.enable` (railties `application/finisher.rb:230-233`). YJIT was disabled by stubbing `RubyVM::YJIT.enable` in the RUBYOPT probe — [Source: railties-8.1.4.1 source on the machine and runner output in this session](file:///data/fw/gems/gems/railties-8.1.4.1/lib/rails/application/finisher.rb)
  - Equal requests: YJIT on 146.6 / 146.7 MB RSS (5,400 / 5,916 requests) vs off 118.6 / 117.9 (5,815 / 5,621 requests, 60 s) — [Source: log.txt runs x-rails-gc, x-rails-dump, m1/m2-noyjit-60s-1x3](file:///data/fw/memprobe/log.txt)
  - Equal time, with boot probe: on 151.0 / 154.3 vs off 120.0 / 120.2 (30 s); 120 s clean: on 166.5 (23,162 requests) vs off 126.5 (11,639) — [Source: log.txt](file:///data/fw/memprobe/log.txt)
  - Where the 28 MB sits (x-rails-gc vs m1-noyjit-60s smaps): thread arenas 35.3 vs 14.2 (+21.1), YJIT code region +6.0, ruby binary text +0.7; brk heap 42.1 vs 41.9 and GC-page mmaps 36.7 vs 36.7 unchanged. glibc in use 85.9 vs 64.9 (+21.0), of which yjit_alloc_size is 14.9 — [Source: out/x-rails-gc-load.smaps, out/m1-noyjit-60s-1x3-load.smaps, matching .malloc and .txt](file:///data/fw/memprobe/out/)
  - Throughput cost of turning it off: 90-97 rps vs 175-197 rps per worker in these runs — [Source: log.txt RESULT lines](file:///data/fw/memprobe/log.txt)
  - Fresh process, 9 requests through `Rails.application.call`: +17.2 MB with YJIT (88.2 -> 105.4) vs +3.6 MB without (88.1 -> 91.8), 2 rounds each; the first request takes 320-341 ms with YJIT vs 51-54 ms without — [Source: /data/fw/memprobe/layers2.out](file:///data/fw/memprobe/layers2.out)
- **2a. 1 thread vs 3 threads** (`rails-o3-1x1` vs `-1x3`, boot probe in both): YJIT on 149.4 / 149.8 vs 151.0 / 154.3; YJIT off 124.9 / 115.9 vs 120.0 / 120.2. The 1-thread worker still has 9 malloc arenas (Puma's reactor and pool threads) and a 36 MB worker-thread arena, since requests run on a pool thread, not the main thread — [Source: log.txt; out/r*-base-1x1-load.smaps and .malloc](file:///data/fw/memprobe/out/)
- **2b. `MALLOC_ARENA_MAX=2`:** YJIT on 146.8 / 155.3 vs 151.0 / 154.3 (2 arenas instead of 11; the allocations move into brk, which grows from 42 to 54 MB); YJIT off 118.2 / 112.7 vs 120.0 / 120.2 — [Source: log.txt; out/r*-arena2-1x3-load.smaps](file:///data/fw/memprobe/out/)
- **3. jemalloc** (`LD_PRELOAD=/usr/lib/x86_64-linux-gnu/libjemalloc.so.2`, Debian 5.3.0-3, installed for this test): 146.8 / 148.8 vs 151.0 / 154.3 (both with boot probe) — [Source: log.txt runs r*-jemalloc-1x3](file:///data/fw/memprobe/log.txt)
- **Django comparison for threads:** gthread 1x3 71.6 MB vs sync-1 67.0 / 66.8 (all with boot probe): 4 arenas, 5.4 MB in thread arenas — [Source: log.txt; out/r1-django-gthread-1x3-load.smaps](file:///data/fw/memprobe/out/)
- **4. Boot vs after load.** Rails worker: 94.7-95.2 MB RSS at boot (11 runs, before any probe) -> 146.6 / 146.7 after 5.4-5.9k requests (clean) -> 166.5 after 23k. Django worker: 49.3-49.8 at boot -> 62.5 / 63.4 after 3.5k / 13k requests. Components that grow in Rails (boot -> load, r1-base-1x3): thread arenas 2.9 -> 38.2, GC-page mmaps 30.4 -> 36.9, YJIT code 0.2 -> 6.1, SQLite mmap 0.5 -> 8.0; brk heap 41.6 -> 42.4 and files 18.8 -> 18.9 stay — [Source: log.txt; out/r1-base-1x3-boot.smaps and -load.smaps](file:///data/fw/memprobe/out/)
- **5. Layering, fresh processes, RSS / USS MB, two rounds each (identical within 0.5 MB except where noted):** — [Source: /data/fw/memprobe/layers.out, layers2.out, layers-py.out](file:///data/fw/memprobe/)

  | layer | Ruby / Rails | Python / Django |
  |---|---|---|
  | bare interpreter | 13.6 / 11.6 (`ruby -e`) | 9.2 / 3.2 (venv `python -c`) |
  | + package manager | 22.6 / 20.4 (`bundler/setup`, 157 features) | n/a |
  | framework, core pieces | 43.1 / 41.4 (`rails` + AR, AC, AV railties; 780 files, 18,193 ISeqs) | 11.8 / 5.7 (`import django`, 81 modules) |
  | framework, full | 57.8-58.2 / 56.0-56.4 (`rails/all`, 1,067 files, 20.4k ISeqs) | 47.5 / 34.0 (`django.setup()`, 606 modules) |
  | + gems (`Bundler.require`) | 59.2-59.4 / 57.5 | n/a |
  | app booted | 86.5-88.2 / 80.3-82.0 (`config/environment`, eager load, 2,201 files, 38.8k ISeqs, 370 GC pages) | 49.5 / 36.3 (gunicorn + `blogsite.wsgi`, 659 modules); 50.1 with URLconf and views |
  | + `GC.start` / `GC.compact` | 88.2 / 88.2 (no change) | `gc.collect()` +0.5 |
  | + `Process.warmup` | 79.3-79.4 (-9 MB; GC pages 370 -> 248) | n/a |
  | + a few requests | 105.4 with YJIT, 91.8 without (9 requests) | 58.2 (3 requests through `django.test.Client`, which itself imports 85 more modules) |

  The attempt to boot with `config.eager_load = false` set before `initialize!` was invalid (`config/environments/production.rb` sets it back to true during initialization; both variants loaded 2,202 files and measured 88 MB), so eager loading was not isolated.
- **6a. `malloc_trim(0)`** in a loaded Rails worker: 155.5 -> 149.6 MB RSS (-5.9). In Django: 67.7 -> 67.0 (-0.7) — [Source: log.txt lines "malloc_trim 1 VmRSS" after x-rails-gc and x-django-trim](file:///data/fw/memprobe/log.txt)
- **6b. `GC.start` / `GC.compact`** in a loaded Rails worker: no reduction (compact +0.2 MB; a second `malloc_trim` after compact -0.2). In a fresh booted process GC.start and GC.compact also change nothing (88.2 -> 88.2) — [Source: log.txt; layers.out](file:///data/fw/memprobe/)
- **6c. `Process.warmup`** in the Puma worker at boot: 95.0 -> 87.9 MB, then 164.1 after 30 s of load (one run, 5,241 requests), above the 146.6-154.3 range of comparable runs. Puma 8.2.1 does not call `Process.warmup` itself (only a Rack builder `warmup` hook exists) — [Source: log.txt run warmup-1x3; grep of puma-8.2.1/lib](file:///data/fw/memprobe/log.txt)
- **6d. GC heap tuning** `RUBY_GC_HEAP_FREE_SLOTS_MAX_RATIO=0.10 RUBY_GC_HEAP_FREE_SLOTS_GOAL_RATIO=0.20`: 148.2 MB (one run, with boot probe) vs 151.0 / 154.3 — [Source: log.txt run gcfree-1x3](file:///data/fw/memprobe/log.txt)
- **pgo-lto Ruby build:** 156.7 MB (one run, with boot probe) vs o3 151.0 / 154.3; 8x3 whole-machine runs also showed the two builds within about 3 MB — [Source: log.txt run r1-pgolto-1x3; results/whole.txt](file:///data/fw/memprobe/log.txt)

### Inferences
- Thread count is a minor factor at this scale: Puma always runs its reactor and pool threads, so even a 1-thread worker uses a non-main malloc arena for request work; going from 1 to 3 threads adds at most about 3 MB, within noise. The 64 MB arena reservations are address space only.
- Allocator choice is a minor factor here: jemalloc and `MALLOC_ARENA_MAX=2` both land within about 5 MB of glibc's default, and `malloc_trim` recovers 6 MB. glibc fragmentation is real (13 MB held but free) yet small next to the 84 MB gap.
- `Process.warmup` belongs before fork in a preloaded master; in a lone worker it gives back 7-9 MB that load takes back (single run, so the higher post-load figure could be noise).
- `require "rails/all"` costs 15 MB over the three railties this blog uses (ActiveStorage, ActionCable, ActionMailer, ActionMailbox, ActionText, ActiveJob and their code), and the app boot step (initializers, eager load of all frameworks, Solid Queue/Cache/Cable, Turbo, the app) adds 29 MB more. Django's `django.setup()` with the default contrib apps costs 36 MB, then the app adds 2-3 MB.

### Gaps
- Eager loading was not isolated (the override was reset by `production.rb`); measuring it needs an env-driven `config.eager_load` on a Fly-only copy of `production.rb`.
- Process.warmup and GC tuning have one run each.
- jemalloc was not tested on Django (its small objects live in pymalloc arenas, which bypass malloc).

## Final attribution: what makes 147 MB vs 62 MB

### Takeaway
For one unshared worker after about 5,000 requests the gap is 84 MB RSS (146.6 vs 62.5). About 45 MB is already there at boot, almost all of it heap holding loaded code and VM metadata for a framework that loads three times as many files; 28 MB is YJIT; about 12 MB is faster request-time growth of the Ruby GC heap and the worker thread's malloc arena; thread arenas, allocator fragmentation and mapped libraries are a few MB each. In the 8-worker shape preloading shares about 42 MB of each Rails worker, which is why the PSS gap (about 110 vs 41) is smaller than the RSS gap (about 150 vs 57).

### Cited Findings
- Component table, single worker, clean runs `x-rails-gc` (146.6 RSS, 5,400 requests) and `x-django-trim` (62.5 RSS, 3,554 requests). MB of RSS; the method column says how each line was obtained — [Source: /data/fw/memprobe/out/x-rails-gc-load.smaps, x-django-trim-load.smaps, matching .malloc/.pymalloc/.txt files, jeprof-*.txt, x-rails-dump.agg](file:///data/fw/memprobe/out/)

  | component | Rails | Django | method and uncertainty |
  |---|---|---|---|
  | Loaded code and VM/interpreter metadata in malloc (ISeqs, method entries, class and constant tables, symbol/fstring tables) | about 50 (boot malloc 56 MB live in jemalloc, of which ISeqs 22 bootsnap + ~6 Prism; resident brk 42 + part of arenas) | about 19 (importlib-attributed allocations; code objects 6.2 MB getsizeof) | jemalloc sampled profile and tracemalloc, about ±5 MB; the two tools count differently |
  | Object heap: Ruby GC slot pages / pymalloc arenas holding non-code objects | 30.9 (500 pages x 64 KB; 16 MB live after full GC, rest garbage and free slots) | about 11-16 (29 MB of pymalloc/anon minus the code share above) | GC.stat and dump_all for Ruby; _debugmallocstats minus tracemalloc importlib share for Python (estimate, ±5 MB) |
  | Other malloc in use (framework and app objects' payloads, caches, C libraries incl. OpenSSL 1.2 MB, SQLite about 0.5-0.9 MB) | about 21 (85.9 glibc in use minus 15 YJIT minus about 50 above) | about 16 glibc in use (part of it is code-related and counted above) | difference of measured totals; ±7 MB |
  | YJIT metadata (Rust heap) | 14.9 (`yjit_alloc_size`; +21 MB of arena RSS vs YJIT off) | 0 | runtime_stats and on/off smaps diff, ±2 MB |
  | YJIT machine code | 6.0 | 0 | anonymous r-xp VMA = code_region_size, exact |
  | malloc held but free (fragmentation, untrimmed) | 13.3 (99.2 system - 85.9 in use; `malloc_trim` returned 5.9) | 0.4 glibc + about 2 pymalloc slack | malloc_stats, _debugmallocstats, exact for the reading |
  | Thread stacks | 0.3 | 0.1 | smaps, exact |
  | Mapped binaries and shared libraries (file-backed, shared across workers) | 18.0 (ruby binary 6.0, C exts 4.8, ssl/crypto 4.4, libc 2.1, other 0.7) | 13.7 (python binary 4.5, ssl/crypto 3.6, libc 2.4, C exts 1.7, other 1.4) | smaps, exact |
  | SQLite database file mmap (page cache, shared across workers) | 8.0 | 7.3 | smaps, exact |

  The Rails rows built from differences overlap (malloc in use 85.9 = code/VM about 50 + YJIT 14.9 + other about 21); the resident total is brk 42.1 + arenas 35.3 + GC pages and malloc mmaps 36.7 + JIT 6.0 + files 18.0 + SQLite 8.0 + stacks 0.3 = 146.4.
- Gap decomposition by experiment (RSS, single worker): boot gap 45.3 MB (94.9 vs 49.6 averages: anonymous 76.8 vs 37.5, files 18.8 vs 13.6); YJIT 28.0-28.8 MB (request-matched on/off); request-time growth with YJIT off 25.3 MB (93.2 -> 118.3) vs Django 12.9 MB (49.6 -> 62.5), of which the SQLite mmap is 7.5 vs 6.8 in each; threads 1 -> 3 at most about 3 MB; allocator swaps 0-5 MB — [Source: log.txt and smaps files cited above](file:///data/fw/memprobe/log.txt)
- Sum check: 45.3 (boot) + 28.4 (YJIT) + 12.4 (extra growth: 25.3 - 12.9) = 86.1 MB against a measured gap of 84.1 MB — [Source: arithmetic on the figures above](file:///data/fw/memprobe/log.txt)
- 8-worker shape: Rails worker RSS - PSS = 41.8 MB (135.6 - 93.8) of preload sharing; Django 16.3 MB (57.3 - 41.0), almost all file-backed — [Source: log.txt run w8-*](file:///data/fw/memprobe/log.txt)

### Inferences
- The difference is mostly loaded code and metadata (about 30-35 MB more than Django at boot, from ISeqs, method tables and classes for 2,277 files vs code objects for 700 modules) and YJIT (28 MB: 15 MB metadata, 6 MB code, the rest arena overhead). Object-heap sizing adds about 10-15 MB, because the Ruby GC keeps pages sized for its allocation rate (31-40 MB of pages for 16 MB of live objects) and never returns them, while CPython's refcounting frees most request garbage immediately. Thread-related arenas and malloc fragmentation are each under about 6 MB in this app.
- For PSS in the production shape, preloading already shares about 42 MB per Rails worker; the remaining private memory (80-88 MB USS at 2.3k requests per worker, more later) is YJIT, the thread arena and GC pages dirtied after fork, plus the part of the boot heap that GC marking and allocation have written to.
- The levers this suggests, in order of measured size: YJIT on or off (28 MB, at half the throughput); loading fewer frameworks than `rails/all` (15 MB measured at the require layer); periodic or post-request `malloc_trim` (about 6 MB); and keeping the request count in mind when reading any single Rails memory number.

### Gaps
- The split of the 45 MB boot gap between Rails frameworks, other gems and the app is measured only at layer granularity (bundler 9 MB, three railties 20.5 MB, the rest of rails/all 15 MB, gems 1 MB, app boot and eager load 29 MB); no per-gem malloc attribution was made.
- Growth beyond 23k requests was not followed, so whether Rails workers plateau (and where) is open.
- All numbers are for this blog app on Debian trixie with glibc 2.41 (`ldd --version`: Debian GLIBC 2.41-12+deb13u6), one machine type; a larger app would shift the balance toward loaded code.
- Machine state at the end: `pgrep -af "puma|gunicorn|wrk"` returned nothing; the 100 MB `dump_all` JSON was deleted; helper scripts and results remain in `/data/fw/memprobe/` (15 MB).
