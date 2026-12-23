# Ruby vs Python, edge against edge

Ruby master against CPython main, both built from source with the same clang on one M2 Pro. We wrote every workload in both languages: same algorithm, same output (checked by checksum), standard library only. Python gets every variant Ruby gets, and we count its fastest config for each benchmark: PGO+LTO, JIT on or off, free-threaded, tail-call interpreter, mimalloc.

**Status, December 22, 2026: under review, nothing filed upstream.** Results that need a patch are labelled "proposed patch".

## Results

**Are We Fast Yet** (14 small cross-language benchmarks): Ruby master with ZJIT wins 13, by 4.4x at the median (1.6x on NBody to 6.9x on Permute). It loses Mandelbrot, 0.55x: all the work is one call with a hot loop, and ZJIT compiles a method only after 30 calls.

**Web-style workloads**, milliseconds, lower is better. Ratios are Python's time over Ruby's.

| Workload | Python, fastest | Ruby, default build | Ruby, PGO build + idiomatic code | Ruby + proposed patches |
|---|---:|---:|---:|---:|
| JsonApi | 198 | 98 (2.0x) | 101 (1.96x) | |
| HtmlRender | 155 | 115 (1.35x) | 90 (1.72x) | |
| OrmHydrate | 161 | 81 (2.0x) | 76 (2.1x) | |
| RequestParse | 172 | 175 (tie) | 111 (1.54x) | |
| Router | 173 | 252 (0.69x) | 93 (1.85x) | |
| ReportAggregate | 160 | 234 (0.68x) | 192 (0.83x) | 141 (1.14x) |
| TextProcessing | 118 | 197 (0.60x) | 158 (0.75x) | 122 (0.97x, tie) |
| SessionSign | 183 | 244 (0.75x) | 235 (0.78x) | 102 (1.79x) |

Ruby runs with ZJIT; YJIT is within a few percent. The Python column runs the published code. Two Python variants are faster: the slots-dataclass ReportAggregate (see below) and the one-shot `hmac.digest`, against which patched SessionSign leads 1.69x (102 against 173). "Idiomatic code" is a rewrite a Rubyist would write anyway, such as `match?` with `find` in the router. Each one is in `web/ruby/variants/`, and Python gets the matching version (`research/python_counterparts/`). CPython ships with PGO+LTO; Ruby's PGO recipe is `research/build.md`.

**Where Ruby still loses**, most important first:

1. **ReportAggregate with records on both sides** (Ruby `Data` against a Python slots dataclass): Python 120 ms, Ruby with patches 127 (6% behind), Ruby without patches 158 (Python 1.31x faster).
2. **TextProcessing** ties only with the `gsub` patch. Ruby still loses on whitespace `split`, tag stripping and slug building.
3. **SessionSign** without the openssl gem patch.
4. **Mandelbrot**, until ZJIT compiles hot loops.
5. **Benchmarks Game reverse-complement**: Python 1.5x faster (measured under load, so rough).

## Review the patches

[`patches/README.md`](patches/README.md) lists seven Ruby patches and one openssl gem patch. Each one has the issue or PR text we would file, its tests, how we verified it, and what we did not test. We'd like to know:

- Is the fix right, and is it the fix Ruby core would want?
- What will a maintainer ask that we haven't tested?
- Which patch would you not send?

Claude Code agents wrote most of this code, and a second agent reviewed each patch adversarially (its verdicts are in the `research/` notes). Human review is the step that's missing.

## Check the method

- **Runner:** `bench/run_candidates.py`. 3 fresh processes of 12 iterations each, scored by the median of the second half (after JIT warm-up), in shuffled config order. A config whose checksum differs fails.
- **Workloads:** `web/ruby/workloads.rb` and `web/python/workloads.py`.
- **Clean runs:** `results/candidates-clean-*.json` (December 22, idle machine, mains power). `logs/candidates/rerun-b.log` marks the rounds that ran under load.
- **Rerun a comparison:** `python3 bench/run_candidates.py web --only pgo-zjit,python-3.16a --round mine`. The interpreters aren't in the repo; build them from the commits and recipes in `research/build.md`.

The earlier, longer write-up is [`docs/report.md`](docs/report.md): concurrency, memory, tokens, the Benchmarks Game, and the Ractor garbage-collection bug we filed as [#22798](https://bugs.ruby-lang.org/issues/22798).
