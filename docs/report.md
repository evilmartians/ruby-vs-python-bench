# Ruby vs Python: edge against edge

> **Status, December 22, 2026: work in progress, under review. Nothing is filed upstream yet.** Results from patched builds are labelled "proposed patch" until the patch is merged.
>
> Where to look:
> - **Harness and workloads:** `bench/` (runners), `web/ruby/workloads.rb` and `web/python/workloads.py`. Idiomatic Ruby variants are in `web/ruby/variants/`, and their Python counterparts in `research/python_counterparts/`.
> - **The clean runs (Dec 22, idle machine, mains power):** `results/candidates-clean-web-1.json`, `results/candidates-clean-web-2.json`, `results/candidates-clean-awfy.json`. The log is `logs/candidates/rerun-b.log`; it marks the rounds that ran under load.
> - **Proposed patches and the issue or PR text for each:** `patches/` (start at `patches/README.md`). The research behind each one, with notes and an adversarial review: `research/reportagg/` (`Array#<=>`, `Array#count`/`#sum`, ZJIT receiver type; the merge-ready set is `pr/proposed-core/`), `research/textproc/` (`String#gsub`), `research/sessionsign/` (openssl gem HMAC one-shot), `research/upstream/` (Bignum and GMP, macOS LTO configure, JIT loop warm-up).
> - **Builds:** `research/build.md` has the PGO+LTO recipe. Interpreter sources and builds are not in the repo; every build is rebuilt from a commit hash, the scripts and the patches.


Ruby master (4.1.0dev) against CPython main (3.16.0a3), built from source on the
same day, on web-app workloads, a standard cross-language suite, concurrency,
and source-code tokens.

## What runs

**Interpreters** (built from source, December 21, 2026, `opt/`):

| Config | Build |
|---|---|
| `ruby-4.1dev`, `-yjit`, `-zjit` | ruby/ruby master `3732ab9`, `-O3`, YJIT and ZJIT compiled in |
| `python-3.16a`, `-jit` | python/cpython main `096bd53`, `--enable-optimizations --with-lto` (PGO+LTO, as releases ship), `--enable-experimental-jit=yes-off`, toggled with `PYTHON_JIT` |
| `python-3.16a-ft` | same commit, `--disable-gil` (free-threaded), PGO+LTO |
| `ruby-4.0.5-yjit`, `python-3.14.5` | Homebrew releases, for reference |

Both link Homebrew OpenSSL 3.6.5. Ruby's openssl extension needs
`PKG_CONFIG_PATH` pinned to `openssl@3` when `openssl@4` is also installed.

**Suites:**

- `awfy`: [Are We Fast Yet](https://github.com/smarr/are-we-fast-yet) (Marr et al., DLS 2016), 14
  benchmarks ported to each language under the same rules. One local patch: the Ruby port's
  `Set` class is renamed `SomSet`, because Ruby 4.0 made `Set` a core class and Havlak crashes
  on the collision. The work is unchanged.
- `web`: eight request-path workloads in `web/`, standard library only, the same data from the
  same seeded generator, each verified by a checksum that must match across languages:
  JSON API round trip, HTML rendering with escaping, Rails-style routing, raw HTTP request
  parsing, ORM-style hydration with type casting and validation, collection reporting,
  Markdown-subset rendering, signed session cookies (HMAC-SHA256).

**Method** (`bench/run.py`): every benchmark and config runs in 3 fresh processes of 12
iterations. The score is the median iteration over the second half of each process (steady
state, after JIT warm-up). Config order is shuffled each round. Peak memory is max RSS from
`/usr/bin/time -l`. Machine: Apple M2 Pro (6 performance + 4 efficiency cores), 32 GB, macOS 26.7.

- `benchmarksgame`: the [Benchmarks Game](https://benchmarksgame-team.pages.debian.net/benchmarksgame/fastest/ruby-python3.html)'s
  fastest Ruby and Python program for each of its ten tests (as listed on December 21, 2026),
  at the site's input sizes and command lines (`ruby -W0`, `python3 -OO`), in `benchmarksgame/`.
  Score: best elapsed time of 3 runs, as on the site; every config's output must hash the same.
  Local patches: three Ruby programs (binary-trees, fannkuch-redux, mandelbrot) counted cores from
  Linux-only `/proc/cpuinfo` and now call `Etc.nprocessors`; Python programs start through
  `pyfork.py`, which picks the fork start method (Linux's default; macOS defaults to spawn); and
  Python runs get `DYLD_FALLBACK_LIBRARY_PATH=/opt/homebrew/lib`, because pidigits and
  regex-redux load GMP and PCRE2 through ctypes, and without it macOS finds no GMP and its own
  older PCRE2. The three text tests read fasta output (1.3 GB): `benchmarksgame/make_inputs.sh`.
- `servers`: memory and throughput of a one-endpoint JSON API in FastAPI (Uvicorn) and Roda
  (Puma), in `servers/`. The only suite with third-party packages; see `servers/run.sh`.

**Concurrency** (`concurrency/`): N workers each build a workload and run it K times. Ruby:
threads (GVL), Ractors, forked processes. Python: threads on the GIL build, threads on the
free-threaded build, subinterpreters (`InterpreterPoolExecutor`), forked processes.
A second set, `concurrency/kernels.{rb,py}` (`bench/kernels_run.py`), splits one job into 48
tasks across N workers on four CPU kernels: Mandelbrot, fannkuch, binary trees, and k-mer
counting over one shared 8M-character string. The shared string is the point: Ractors get it
made shareable, Python threads read it in place, forked processes inherit it.

**Tokens** (`tokens/count.py`): equivalent programs counted with OpenAI's `o200k_base` and
`cl100k_base`, comment and blank lines removed. Corpora: AWFY (line-for-line ports),
`web/` (mirrored by construction) and Rosetta Code (1,214 tasks solved in both languages,
first listed solution).

## Reproduce

```sh
python3 bench/run.py web awfy          # writes results/run.json
benchmarksgame/make_inputs.sh && python3 benchmarksgame/run.py   # results/benchmarksgame.json
python3 bench/conc_run.py              # results/conc.json
python3 bench/kernels_run.py           # results/kernels.json
servers/run.sh                         # prints a table; needs the packages listed in it
tokens/.venv/bin/python tokens/count.py --json results/tokens.json
```

## Changes from the second session, December 21, 2026

A second session merged its work into this folder. What changed, and what it found:

**Three suites were added, checked at small sizes only:**
- `benchmarksgame/` (described above). A small-input run (`--small --reps 1`) passes: all ten
  tests run on `ruby-4.1dev-yjit`/`-zjit` and `python-3.16a`/`-jit`/`-ft`, and the outputs
  agree. The full-size run hasn't been done.
- `concurrency/kernels.{rb,py}` and `bench/kernels_run.py` (described above). Checked at small
  sizes on these builds, Ractors and the free-threaded build included: every mode returns the
  same answer. Not run at full size.
- `servers/`: FastAPI vs Roda. An earlier run on Ruby 4.0.5 and Python 3.14.5: Roda on Puma
  idled at 32 MB and FastAPI at 55 MB; async FastAPI (uvloop) served about 11,500 requests a
  second and Roda with YJIT about 16,000. Not run on these builds.

**The Benchmarks Game splits Ruby vs Python five tests each way, on a December 2024 Ruby.** Ruby
3.4 wins the loop-and-math tests (fannkuch-redux, n-body, spectral-norm, mandelbrot,
binary-trees); Python 3.13 wins the text tests, and its two biggest wins (pidigits, regex-redux)
call GMP and PCRE2 directly, marked "*" on the site. The page measures a December 2024 Ruby,
so rerunning it on these builds answers a question readers will ask.

**Timings from 11:30 to 14:00 on December 21 are unreliable.** The laptop ran at load average 25 to 31 then
(ffmpeg jobs and Photos indexing), and the same Ruby run varied from 76 to 139 seconds. The
web numbers in `results/web.log` come partly from that window. Rerun every suite on an idle
machine before publishing, one suite at a time. A Linux run in containers (official images,
Ruby 4.1.0-preview2, Python 3.15.3 and 3.16.0a3) was dropped for the same reason.

**The web ports are equivalent, and Python 3.16 leads on 6 of 8:**
- The ports look equivalent: same data, same regexes, idiomatic on both sides. One asymmetry:
  `ReportAggregate` in Ruby builds per-customer arrays with `group_by` before summing, where
  Python adds totals into a `defaultdict` as it goes. It's idiomatic, but Ruby allocates more.
  Fixed later the same day: Ruby now adds into a `Hash.new(0)` in one pass, as Python does.
  The checksum is unchanged.
- So far Python 3.16 (PGO+LTO) beats Ruby 4.1 with YJIT on 6 of the 8 web workloads;
  Ruby wins `JsonApi` and `HtmlRender`. The page should show both pictures: Ruby ahead on plain
  loops and math, Python ahead or even on web-style code where its C-implemented builtins carry
  the work.

## Where the time goes in the four workloads Python leads

Profiled on December 21 with stackprof (Ruby master, YJIT, CPU mode) and cProfile (Python main),
five passes after three warm-up passes. Shares are of Ruby's samples.

| Workload | Ruby: biggest costs | Python: biggest costs |
|---|---|---|
| Router | `Regexp#match` 43%, GC 22% (the `MatchData` per attempt) | `Pattern.fullmatch` 44%, the loop itself 50% |
| TextProcessing | GC 71% (sweeping 59%), `String#gsub` 22% | `Pattern.sub` 48% |
| OrmHydrate | `Time.new(string)` 46%, GC 27% | the loop and object setup; `datetime.fromisoformat` is 3% |
| SessionSign | `OpenSSL::HMAC.new` 29% and `#hexdigest` 11%, GC 35% | HMAC 15%, `json` 35% |

**stackprof's GC shares are wrong: GC is a small part of Ruby's time, and tuning it changes
nothing.** Ruby's own counters (`GC.stat`) put GC at 13 ms of a 210 ms TextProcessing iteration
(6%). Timed directly, TextProcessing ran 202 to 207 ms (best of 3 interleaved rounds) with large
initial heaps, a 64 MB malloc limit, a 2x growth factor, or GC disabled outright, against 206 ms at
defaults; Python ran 134 ms. (The machine was busy with the Benchmarks Game suite, so single
rounds varied up to 299 ms; the best-of-3 figures agree.) Read the table's non-GC rows relative
to each other.

The time is in C code under each standard library: Onigmo against `re` for regexes, Ruby's
general `Time.new` string parser against a dedicated ISO 8601 parser, and the cost of setting up
an `OpenSSL::HMAC` per signature.

## OrmHydrate parses times as UTC (December 21, evening)

Ruby's port called `Time.new(string)`, which converts to local time; Python's
`datetime.fromisoformat` returns a naive datetime and looks up no zone. The Ruby port now
calls `Time.new(string, in: "UTC")`, which is also what ActiveRecord does with its default
`default_timezone = :utc`. The checksum is unchanged. Ruby's OrmHydrate went from about 250 ms
to 96 ms (YJIT), against Python 3.16's 174 ms (JIT).

The local-time path had a second cost on macOS: in a forked child, `Time.new(string)` ran about
450 times slower than in the parent (0.45 ms against 1 µs a call), which made the concurrency
sweep's "ruby processes" row for OrmHydrate 1.6 to 4.6 passes a second. Linux has no such
penalty as far as we know; it wasn't tested here. The first full sweep's OrmHydrate rows are
superseded by `results/conc-ormhydrate-utc.json`, and the web number by
`results/web-ormhydrate-utc.json`.

## Memory (`bench/mem_run.py`)

Every process a concurrency run starts, the parent and each forked worker, reports its own
lifetime peak footprint as it exits (`MEMREPORT=1` in `concurrency/conc.{rb,py}`, read through
macOS `proc_pid_rusage`). The score is their sum. Footprint counts the pages a process has
written, so pages a forked worker still shares with its parent are charged to the parent once.
An earlier version sampled the tree with `footprint` and missed short-lived workers; its log is
`logs/mem-sampled-v1.log` and shouldn't be used.

## SessionSign: OpenSSL stops scaling inside one process (December 21, evening)

SessionSign scaled to 7x in forked processes but peaked at 6 workers in Ruby Ractors, Python
subinterpreters and Python free-threaded threads. `concurrency/sign_probe.{rb,py}` swap its
HMAC-SHA256 for one built on a hash that doesn't link OpenSSL (Ruby `Digest::SHA256`, Python
`_sha2`, HACL*). Results in `logs/sign-probe.log`, passes per second at 1, 6, 10 workers:

| | OpenSSL HMAC only | non-OpenSSL HMAC only |
|---|---|---|
| Ruby Ractors | 319, 629, 528 (1.7x) | 1,160, 6,259, 7,047 (6.1x) |
| Python subinterpreters | 571, 797, 653 (1.1x) | 791, 4,346, 5,410 (6.8x) |
| Python free-threaded | 717, 863, 670 (0.9x) | 922, 3,330, 1,622 (1.8x) |
| Ruby processes | 296, 1,748, 2,184 (7.4x) | 1,094, 5,880, 7,219 (6.6x) |
| Python processes | 604, 2,910, 4,016 (6.6x) | 839, 4,555, 5,814 (6.9x) |

OpenSSL 3.6.5's HMAC doesn't scale across threads of one process in either language, and
scales normally across processes. Copying one prepared HMAC context per signature, instead of
creating a new one, doesn't help either (Ruby Ractors 745, 999, 780), so the contention is in
state OpenSSL shares inside a process; we didn't pin down which. Python's free-threaded build
also stops scaling past 6 workers without OpenSSL, a separate limit.

The Ruby port also called `OpenSSL.secure_compare`, which hashes both strings with
`OpenSSL::Digest` before comparing: more OpenSSL work per request, and extra work Python's
`hmac.compare_digest` doesn't do. It now does what Rails' `ActiveSupport::SecurityUtils.secure_compare`
does, a length check and `OpenSSL.fixed_length_secure_compare`. The checksum is unchanged. With
that change and no OpenSSL HMAC, Ruby Ractors scale 6.9x (523, 3,035, 3,622), level with
processes. Single-core, Ruby's SessionSign went from 186 to 249 passes a second (Python: 284);
with the `Digest` HMAC it's 523, against Python's 301 with `_sha2`. The benchmark keeps
`OpenSSL::HMAC`, as Rails' `MessageVerifier` uses it. Reruns: `results/web-sessionsign-cmp.json`,
`results/conc-sessionsign-cmp.json`.

## HtmlRender in a Ractor: a garbage-collection regression on Ruby master

Filed upstream as [Bug #22798](https://bugs.ruby-lang.org/issues/22798) on December 21, 2026, with the reduced script in `upstream/ractor_heap_repro.rb` (report text: `upstream/ractor-heap-bug-report.md`; `upstream/fresh_master.sh` rebuilds master and reruns it).

In the memory run, one HtmlRender Ractor peaked at 68 MB against 24 MB for the same work on a
thread, and the gap grew with run length (28, 43, 51, 76 MB at 1k, 3k, 9k, 27k passes; the
thread stays at 25 MB). Ruby 4.0.5 doesn't do this: Ractor and thread both peak at 19 MB with
identical GC counts.

What we found on master `3732ab9` (27,000 passes, `GC.stat` read inside the Ractor, which is
per-Ractor on master):

- The Ractor's heap stays at 7 pages and never grows; the thread's grows to 135.
  `RUBY_GC_HEAP_*_INIT_SLOTS` don't change the Ractor's heap.
- So the Ractor runs 69,652 minor collections against the thread's 809 (86 times as many),
  and objects still in use during a pass survive enough of them to be promoted to the old
  generation.
- Promoted strings are freed only by a major collection, which Ruby starts when memory held
  by old objects passes `oldmalloc_increase_bytes_limit`. That limit grew to 58 MB.
  Capping it (`RUBY_GC_OLDMALLOC_LIMIT_MAX=16777216`) brings the peak from 72 to 43 MB.
- Live malloc'd memory at the end is 8.2 MB in the Ractor (9.1 MB on the thread), but macOS
  malloc holds 68 MB of dirty pages; `malloc_zone_pressure_relief` releases none of it, so
  the rest is fragmentation.
- Time cost is small: these minor collections are cheap on a 7-page heap (HtmlRender's
  single-Ractor throughput is 4% below a thread's).

JsonApi and Router Ractors were small (34 and 22 MB at 10 workers), so the effect depends on
how much a workload allocates in malloc'd strings. The memory results for Ractors describe
this master build, not a release.

**Cause: a Ractor's heap starts at the minimum size and doesn't grow under steady garbage.**
On master a Ractor's objspace starts at `gc_params.ractor_heap_init_bytes`, which defaults to
`heap_init_bytes_min()`, while main's starts at `GC_HEAP_INIT_BYTES` (2.5 MB)
(`objspace_heap_init_bytes` in `gc/default/default.c`). A heap grows only when a collection
frees fewer than 20% of its slots, and a workload that makes mostly short-lived garbage frees
far more than that on every minor collection, so the Ractor's heap stays at its minimum. The
Ractor's size has its own setting, `RUBY_GC_RACTOR_HEAP_INIT_BYTES`; `RUBY_GC_HEAP_INIT_SLOTS`
and `RUBY_GC_HEAP_FREE_SLOTS_MIN_RATIO=0.6` change nothing. HtmlRender, 27,000 passes, one Ractor:

| Setting | Minor GCs | Major GCs | Heap pages | Peak |
|---|---|---|---|---|
| thread (main objspace) | 809 | 2 | 135 | 25 MB |
| Ractor, default | 69,652 | 27 | 7 | 72 MB |
| Ractor, `RUBY_GC_RACTOR_HEAP_INIT_BYTES=2621440` (main's default) | 896 | 1 | 94 | 26 MB |
| Ractor, `=4194304` | 573 | 1 | 144 | 33 MB |

Related upstream, none describing this: [Feature #22227](https://bugs.ruby-lang.org/issues/22227)
(per-Ractor GC, merged as ruby/ruby#18194; doesn't say how a Ractor's heap is sized),
[Bug #22455](https://bugs.ruby-lang.org/issues/22455) and open PR ruby/ruby#19707 (lowering what
an idle Ractor costs, the opposite pressure), [Bug #22454](https://bugs.ruby-lang.org/issues/22454)
(heaps of exited Ractors; reporter says fixed on preview2).
