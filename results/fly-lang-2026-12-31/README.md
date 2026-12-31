# Ruby 4.1.0 against Python 3.15.3 on Linux (December 31, 2026)

The language benchmarks on released interpreters, run on a Fly.io performance-8x machine (x86-64, Debian trixie, GCC 14). The December 21 tables in the top README ran on an M2 Pro against Ruby master and CPython main, so these numbers do not line up with them.

- **Ruby 4.1.0** (`149c31e378`): the default `-O3` build and a PGO + LTO build, each with YJIT and ZJIT. Ruby's figure is the faster of the two JITs.
- **Python 3.15.3**: four builds of the official Docker image recipe (`--enable-optimizations --with-lto`): as is, with the JIT on (`--enable-experimental-jit=yes-off`, `PYTHON_JIT=1`), free-threaded (`--disable-gil`), and the tail-calling interpreter (`--with-tail-call-interp`, clang 21). Python's figure is the fastest of the four. The free-threaded build sat out the Benchmarks Game.
- **Method**: `bench/run.py` and `benchmarksgame/run.py` with `BENCH_CONFIGS=fly` (`bench/fly_configs.py`, driver `bench/fly_lang.sh full`). 3 fresh processes x 12 iterations, median of the second half, shuffled order; Benchmarks Game best of 3. Every config's checksum or output hash agreed.
- **Files**: `fly-web-awfy.json`, `fly-benchmarksgame.json`; `python3 summarize.py` prints the tables.

## Results (ratio above 1 means Ruby is faster)

| Suite | Ruby -O3 | Ruby PGO + LTO |
|---|---|---|
| Web workloads, geomean of 8 | 1.13x | 1.39x |
| AWFY, geomean of 14 | 3.29x | 3.62x |

**Web workloads** (ms; Ruby -O3 / Ruby PGO / Python, with Python's fastest build):

| Benchmark | Ruby -O3 | Ruby PGO | Python | -O3 | PGO |
|---|---|---|---|---|---|
| JsonApi | 186 | 146 | 368 (plain) | 1.98x | 2.52x |
| HtmlRender | 205 | 150 | 314 (JIT) | 1.53x | 2.09x |
| Router | 223 | 190 | 376 (tail-call) | 1.69x | 1.98x |
| RequestParse | 358 | 276 | 349 (tail-call) | 0.98x | 1.26x |
| OrmHydrate | 189 | 158 | 322 (JIT) | 1.70x | 2.04x |
| ReportAggregate | 396 | 334 | 308 (tail-call) | 0.78x | 0.92x |
| TextProcessing | 384 | 301 | 238 (JIT) | 0.62x | 0.79x |
| SessionSign | 731 | 701 | 484 (tail-call) | 0.66x | 0.69x |

The same three workloads lose as on the Mac (ReportAggregate, TextProcessing, SessionSign), at about the same ratios; the patches in `patches/` were not applied here.

**Benchmarks Game** (seconds, -O3 ratio / PGO ratio): Ruby leads fannkuch-redux (2.28x / 2.22x), n-body (1.71x / 2.07x), spectral-norm (1.54x / 1.76x), binary-trees (1.72x / 1.66x), mandelbrot (1.06x / 1.40x) and fasta (1.18x / 1.02x). Python leads k-nucleotide (0.43x / 0.55x), reverse-complement (0.62x / 0.57x), regex-redux (0.17x / 0.19x: Python's program calls PCRE2 with its JIT through ctypes) and pidigits (0.09x / 0.08x: Python's program calls GMP's `mpz` through ctypes). The Mac run shows the same four losses.

**Memory**: on the web workloads a Ruby process peaks at 29 to 52 MB RSS against 19 to 21 MB for Python, 1.5 to 2.7x.
