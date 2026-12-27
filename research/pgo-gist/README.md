# Ruby with PGO: 8 to 9% faster on Rails benchmarks

CPython's `--enable-optimizations` builds the interpreter with profile-guided optimization (PGO), and the official Python Docker image is built with it and with LTO. Ruby has no PGO option, and the official Ruby image uses a plain `./configure`. This gist measures what PGO would give Ruby on Rails-shaped workloads.

**What PGO is.** The interpreter is built twice. The first build is instrumented to count which functions and branches run. A training workload runs on it, and the second build uses those counts: the compiler inlines the hot paths, keeps them together in memory and lays out branches for the common case.

## Results

Ruby master 8b26712bad (4.1.0dev, December 21, 2026; in the history of the 4.1.0 release, 225 commits before the tag), four builds of the same commit with GCC 14.2:

- **-O3**: the default build (`optflags=-O3 -fno-fast-math`)
- **LTO**: `-flto=auto -ffat-lto-objects`, the form Ruby's GCC LTO CI job uses
- **PGO**: PGO without LTO
- **PGO+LTO**: both

Five benchmarks from [ruby-bench](https://github.com/ruby/ruby-bench) (ad736c2): railsbench, lobsters, erubi-rails, shipit, activerecord. Rails 8.1.4.1, except erubi-rails, which ruby-bench locks to Action Pack 8.0.3. Each in the interpreter, YJIT and ZJIT, on an idle Linux x86-64 machine. Ratios are -O3 time over build time, computed within each round, geometric mean of 5 benchmarks x 3 rounds:

| Mode | LTO vs -O3 | PGO vs -O3 | PGO+LTO vs -O3 | PGO+LTO vs LTO |
|---|---|---|---|---|
| interpreter | 1.00x (faster in 7 of 15) | 1.10x (15 of 15) | 1.08x (15 of 15) | 1.08x (15 of 15) |
| YJIT | 1.01x (8 of 15) | 1.07x (15 of 15) | 1.08x (15 of 15) | 1.06x (15 of 15) |
| ZJIT | 1.03x (12 of 15) | 1.07x (13 of 15) | 1.09x (15 of 15) | 1.06x (12 of 15) |

PGO+LTO vs -O3 per benchmark, geometric mean of 3 rounds:

| Benchmark | interpreter | YJIT | ZJIT |
|---|---|---|---|
| railsbench | 1.12x | 1.05x | 1.06x |
| lobsters | 1.03x | 1.09x | 1.06x |
| erubi-rails | 1.11x | 1.13x | 1.17x |
| shipit | 1.04x | 1.06x | 1.09x |
| activerecord | 1.09x | 1.06x | 1.08x |

- **PGO+LTO beat -O3 in all 45 comparisons.**
- **LTO alone gives 0 to 3%, and PGO alone gives 7 to 10%.** The gain comes from PGO.
- **GCC's PGO build of Ruby needs `-fno-reorder-blocks-and-partition`.** Without it, GCC splits hot and cold code into `.text.hot` and `.text.unlikely`, and `vm.o` fails to assemble ("can't resolve .text.hot - .L46"): the interpreter's computed-goto label table can't span the two sections. Any `--enable-pgo` for GCC needs this flag.

### The Ruby 4.1.0 release

The same four builds and benchmarks on the 4.1.0 release (149c31e378, December 25, 2026), on the same machine:

| Mode | LTO vs -O3 | PGO vs -O3 | PGO+LTO vs -O3 | PGO+LTO vs LTO |
|---|---|---|---|---|
| interpreter | 1.01x (faster in 7 of 15) | 1.10x (14 of 15) | 1.09x (15 of 15) | 1.09x (15 of 15) |
| YJIT | 0.99x (5 of 15) | 1.07x (14 of 15) | 1.08x (14 of 15) | 1.08x (15 of 15) |
| ZJIT | 1.03x (11 of 15) | 1.06x (9 of 15) | 1.08x (14 of 15) | 1.06x (14 of 15) |

PGO+LTO beat -O3 in 43 of 45 comparisons. Per benchmark (interpreter / YJIT / ZJIT): railsbench 1.13 / 1.08 / 1.07, lobsters 1.05 / 1.10 / 1.05, erubi-rails 1.10 / 1.08 / 1.17, shipit 1.07 / 1.05 / 1.04, activerecord 1.12 / 1.07 / 1.09. The training run had one timeout (a Ractor test, 60 seconds on the slow instrumented build) among 5,285 tests.

**Memory: no difference.** RSS with PGO+LTO matches -O3 within run-to-run noise in every mode.

## The benchmarks

These are the five Rails benchmarks from ruby-bench's "headline" category, the 16 benchmarks the YJIT and ZJIT teams track. Each request goes straight to the app's Rack interface (`app.call(env)`) in the same process: no web server, no network, and SQLite as the database. So the times are mostly Ruby and Rails code.

- [railsbench](https://github.com/ruby/ruby-bench/tree/main/benchmarks/railsbench): a small app made with `rails g scaffold post`. 2,000 requests to the post index, post pages and their JSON versions.
- [lobsters](https://github.com/ruby/ruby-bench/tree/main/benchmarks/lobsters): the [Lobsters](https://github.com/lobsters/lobsters) app, the Rails code behind lobste.rs. A wide range of routes, with logins and CSRF tokens.
- [shipit](https://github.com/ruby/ruby-bench/tree/main/benchmarks/shipit): an app built on [shipit-engine](https://github.com/Shopify/shipit-engine), Shopify's open source deployment tool. A wide range of HTML and JSON API routes.
- [erubi-rails](https://github.com/ruby/ruby-bench/tree/main/benchmarks/erubi-rails): Rails view rendering only. It renders a stubbed view from Discourse, again and again.
- [activerecord](https://github.com/ruby/ruby-bench/tree/main/benchmarks/activerecord): Active Record without the rest of Rails. Repeated queries on a SQLite table.

## Build time

On this machine the default build takes 3.5 minutes. PGO takes 8.5: the instrumented build (3.5), the training run (under a minute) and the rebuild (4.3). PGO+LTO takes about 18.5, most of it LTO, which adds little here.

## Training set

The profile comes from 5,214 tests of Ruby's own `test-all` (the `TESTS` list in `vm.sh`), chosen to mirror CPython's PGO training list (`Lib/test/libregrtest/pgo.py`): the core types, regexps, numbers, Marshal, Time, JSON, digests, zlib. Each line of the list in `train.sh` names the CPython tests it stands in for. **The profile contains no Rails code and none of the benchmarks.**

## Machine and method

- Fly.io performance-8x: AMD EPYC, 8 vCPU, 15 GB, Debian trixie, Linux 6.12, GCC 14.2.0.
- Training: `-fprofile-generate -fprofile-update=atomic`, then `-fprofile-use -fprofile-correction -Wno-missing-profile -fno-reorder-blocks-and-partition`.
- Each run is the benchmark's own harness: 10 warm-up and 20 measured iterations per process, reported as "Average of last 20, non-warmup iters".
- The four builds run back to back for each benchmark and mode, in reversed order on even rounds, after a quiet gate (one-minute load under 1.5; it stayed at 1.00).
- All builds share one gem directory, installed for this commit.

## The same on macOS

An earlier run on an Apple M2 Pro (macOS 26.7, Apple clang 21.0.0, ThinLTO, 6 rounds, no PGO-only build) gave the same picture:

| Mode | LTO vs -O3 | PGO+LTO vs -O3 |
|---|---|---|
| interpreter | 1.02x (faster in 22 of 30) | 1.08x (29 of 30) |
| YJIT | 1.03x (24 of 30) | 1.08x (25 of 30) |
| ZJIT | 1.04x (25 of 30) | 1.10x (28 of 30) |

The Mac was in use during the run, and its timings are noisier: shipit under YJIT came out 0.95x there, with times jumping between about 350 ms and 600 ms from round to round for every build. On the idle Linux machine it is 1.06x.

## LTO on macOS needs two workarounds

Ruby built with `-flto` doesn't link on macOS: configure can't read its LTO test object and records no C symbol prefix, and the linked `ruby` needs `-Wl,-export_dynamic` to load extensions. `build.sh` passes `rb_cv_symbol_prefix=_` and the linker flag. Both are filed with patches as [Bug #22830](https://bugs.ruby-lang.org/issues/22830).

## Files

- `vm.sh`: the Linux driver: `setup`, `build <o3|lto|pgo-gen|pgo|pgo-lto>`, `train`, `bench-setup`, `run [rounds]`, or `all 3`
- `results-linux.txt`: every Linux run's average, with the load at its start
- `summarize-linux.rb`: prints the Linux tables from `results-linux.txt`
- `results-linux-4.1.0.txt`: the same for the 4.1.0 release (`ruby summarize-linux.rb results-linux-4.1.0.txt`)
- macOS run: `build.sh` (builds each variant, Homebrew paths), `train.sh` (training run, merged with `llvm-profdata`), `headline_pgo.sh` (benchmark runner), `results.txt`, `summarize.rb`

To reproduce on Linux: `vm.sh all 3`, then `ruby summarize-linux.rb results-linux.txt`. On macOS: `build.sh o3`, `build.sh lto`, `build.sh pgo-gen`, `train.sh`, `build.sh pgo`, `headline_pgo.sh setup`, `headline_pgo.sh run 6`, then `ruby summarize.rb results.txt`.

## Related

- [Feature #19256](https://bugs.ruby-lang.org/issues/19256), "Add PGO support", open since 2022.
