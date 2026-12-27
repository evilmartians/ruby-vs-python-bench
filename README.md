# Ruby vs Python, edge against edge

Ruby master against CPython main, both built from source with the same clang on one M2 Pro. We wrote every workload in both languages: same algorithm, same output (checked by checksum), standard library only. Python gets every variant Ruby gets, and we count its fastest config for each benchmark: PGO+LTO, JIT on or off, free-threaded, tail-call interpreter, mimalloc.

**Status, December 26, 2026: under review.** Results that need a patch are labelled "proposed patch". Filed upstream so far: [Bug #22798](https://bugs.ruby-lang.org/issues/22798) (Ractor GC heap), [ruby/openssl#1205](https://github.com/ruby/openssl/issues/1205) (HMAC one-shot) and [Bug #22830](https://bugs.ruby-lang.org/issues/22830) (macOS LTO configure).

## Studies in this repo

- **Ruby with PGO on Rails benchmarks** ([`research/pgo-gist/`](research/pgo-gist/README.md)): building Ruby with profile-guided optimization makes five Rails benchmarks 8 to 9% faster on Linux, with and without YJIT, on master and on the 4.1.0 release, with no change in memory.
- **Rails against Django** ([`research/frameworks/`](research/frameworks/PLAN.md)): the same blog app built each framework's default way, Ruby 4.1.0 against Python 3.15.3 on an 8 vCPU Linux machine. Rails serves 1.34x the requests of Django's fastest setup (Django with Jinja2) on the same CPUs, 1.48x with a PGO build of Ruby, at a lower median latency. A Rails worker uses more memory, mostly because it loads about three times as much code at boot and YJIT adds 28 MB, yet per GB of memory the two serve about the same: 1,353 requests per second per GB for Rails, 1,275 for Django with Jinja2. Django fits more workers only on machines that run out of memory before Rails can use every CPU ([why Rails uses more memory](research/rails-memory/reports/Rails%20vs%20Django%20worker%20memory.md)). Tables: `ruby research/frameworks/fly/summarize.rb` and `summarize_whole.rb`.
- **Iteration with agents** ([`research/iteration/`](research/iteration/SPEC.md)): how fast an agent changes the same app in Rails, Django, Next.js and Go. The spec is published before any run.
- **Stdlib web workloads and Are We Fast Yet**, below: the first study, run on an M2 Pro.

## Results

**Are We Fast Yet** (14 small cross-language benchmarks): Ruby master with ZJIT wins 13, by 4.4x at the median (1.6x on NBody to 6.9x on Permute). It loses Mandelbrot, 0.55x: all the work is one call with a hot loop, and ZJIT compiles a method only after 30 calls.

**Web-style workloads**, milliseconds, lower is better. Ratios are Python's time over Ruby's, so above 1 means Ruby is faster.

| Workload | Python, fastest | Ruby, default build | Ruby, PGO build | Ruby + proposed patch |
|---|---:|---:|---:|---:|
| JsonApi | 205 | 105 (1.96x) | 106 (1.94x) | |
| HtmlRender | 160 | 109 (1.47x) | 90 (1.78x) | |
| OrmHydrate | 164 | 84 (1.95x) | 78 (2.10x) | |
| RequestParse | 175 | 181 (0.97x, tie) | 138 (1.26x) | |
| Router | 182 | 123 (1.48x) | 98 (1.87x) | |
| ReportAggregate | 165 | 229 (0.72x) | 215 (0.77x) | 189 (0.88x), `Array#<=>`, default build |
| TextProcessing | 122 | 207 (0.59x) | 167 (0.73x) | 133 (0.94x), `gsub`, PGO build |
| SessionSign | 186 | 259 (0.72x) | 253 (0.74x) | 110 (1.74x), openssl gem, PGO build |

Both sides run the code an experienced developer in each language would write first: same algorithm, same data shapes, the obvious standard-library call. We chose each line for idiom, never for speed, and `research/idiomatic/` explains every choice. Ruby's figure is the faster of YJIT and ZJIT. Python's is the fastest of eight CPython main builds. The official Python Docker image and python.org builds use PGO+LTO (CPython's `--enable-optimizations --with-lto`); Ruby's PGO recipe is `research/build.md`, and the default build is master at -O3.

- **Router** finds the route with `find { |r| r.regexp.match?(path) }`, then calls `match` on the winner for its params, so a hit runs the winning regexp twice; Python's loop runs it once. A Ruby `match` method that returns at the first hit, the same work as Python, runs 113 ms on the PGO build.
- **The patch column** ran in separate rounds under heavier load (5 to 7), and its ratio is against Python's fastest in the same rounds. The unpatched ratios in those rounds match the table within 0.02. The `Array#<=>` patch is on the default build, since we have no PGO build with it.
- **Python's own faster variants:** a slots dataclass for ReportAggregate (below), and the one-shot `hmac.digest` for SessionSign, against which patched Ruby still leads 1.65x (111 ms against 183).

**Where Ruby still loses**, most important first:

1. **ReportAggregate.** 0.72x on the default build, 0.88x with the `Array#<=>` patch. With records on both sides (Ruby `Data` against a Python slots dataclass), Ruby with the patch runs 123 ms against Python's 121, 2% behind, and 167 without it.
2. **TextProcessing**, 6% behind even with the `gsub` patch. Ruby still loses on whitespace `split`, tag stripping and slug building.
3. **SessionSign** without the openssl gem patch.
4. **Mandelbrot**, until ZJIT compiles hot loops.
5. **Benchmarks Game reverse-complement**: Python 1.5x faster (measured under load, so rough).

## Review the patches

[`patches/README.md`](patches/README.md) lists three Ruby patches and one openssl gem patch. Each one has the issue or PR text we would file, its tests, how we verified it, and what we did not test. Four more were set aside on December 23 and are in `archive/patches/ruby/` with the reasons. We'd like to know:

- Is the fix right, and is it the fix Ruby core would want?
- What will a maintainer ask that we haven't tested?
- Which patch would you not send?

Claude Code agents wrote most of this code, and a second agent reviewed each patch adversarially (its verdicts are in the `research/` notes). Human review is the step that's missing.

## Check the method

- **Runner:** `bench/run_candidates.py`. 3 fresh processes of 12 iterations each, scored by the median of the second half (after JIT warm-up), in shuffled config order. A config whose checksum differs fails.
- **Workloads:** `web/ruby/workloads.rb` and `web/python/workloads.py`.
- **Rounds behind the table:** `results/candidates-2026-12-22.json`, rounds `idiomatic-web-1` and `-2` (December 24, load 2 to 4), `router-find-1` and `-2` for Router, `idiomatic-patches-1` and `-2` and `idiomatic-hmac-1` and `-2` for the patch column (load 5 to 8), and `p12-o3-1` and `-2` for the records comparison. Logs are in `research/patch-bench/out/`. The December 22 clean runs (`results/candidates-clean-*.json`) ran the code as it was before the idiomatic revision.
- **Rerun a comparison:** `python3 bench/run_candidates.py web --only pgo-zjit,python-3.16a --round mine`. The interpreters aren't in the repo; build them from the commits and recipes in `research/build.md`.

The earlier, longer write-up is [`docs/report.md`](docs/report.md): concurrency, memory, tokens, the Benchmarks Game, and the Ractor garbage-collection bug we filed as [#22798](https://bugs.ruby-lang.org/issues/22798).

## License

MIT, see [LICENSE](LICENSE). The Benchmarks Game programs keep their own 3-Clause BSD license ([`benchmarksgame/programs/LICENSE.md`](benchmarksgame/programs/LICENSE.md)).
