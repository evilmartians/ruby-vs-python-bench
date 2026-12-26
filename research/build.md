# How Ruby is built: a PGO+LTO Ruby to match the PGO+LTO Python

Lane: build options only. Everything here is a build or a correctness check. No timing claims
are made from these runs, because other agents were timing on the same machine. The two short
pidigits comparisons below are labelled indicative and are not results.

## Findings in one screen

1. **Our Ruby is already static.** `opt/ruby-master` and `opt/ruby-master-fresh` both report
   `ENABLE_SHARED=no` and link `libruby.4.1-static.a`, like our CPython (`Py_ENABLE_SHARED=0`).
   Only the Homebrew reference, Ruby 4.0.5, is `--enable-shared`.
2. **The real gap was PGO and LTO.** CPython main is `--enable-optimizations --with-lto`, which on
   macOS with Apple clang means `-fprofile-instr-generate`/`-fprofile-instr-use` plus `-flto=thin`
   (confirmed in `logs/py-jit-make.log`: 413 compile lines with `-fprofile-instr-use`, 986 with
   `-flto=thin`). Our Ruby was `-O3` and nothing else.
3. **Five new Ruby builds from master 8b26712bad**, the commit of `opt/ruby-master-fresh`: LTO,
   PGO+LTO, PGO+LTO with jemalloc, PGO+LTO with `-mcpu=apple-m2`, and plain `-O3` with a one-line
   bignum patch. All five pass the checksum of all eight web workloads in interpreter, `--yjit`
   and `--zjit` modes (24 of 24 each). LTO and PGO+LTO also pass `make btest` (2,162 tests).
4. **Ruby's configure breaks under `-flto` on macOS**, and the fix is one cache variable
   (`rb_cv_symbol_prefix=_`). Details below. This is worth an upstream bug report.
5. **The pidigits "regression" is not a master regression.** It comes from linking GMP: our master
   builds link GMP (`--with-opt-dir=...:/opt/homebrew/opt/gmp`), and Homebrew's 4.0.5 is
   `--without-gmp`. Ruby's bignum code then sends every division over 20 digits to GMP, including
   the near-equal-size, one-digit-quotient divisions pidigits does, and converting both operands
   to GMP and back costs more than the division. Ruby 4.0.10 and 3.4.13 built with GMP (from mise)
   show the same slowdown. A one-line patch fixes it and keeps GMP for large quotients.

## How each side is built today

| | CPython main (`opt/python-main`) | Ruby master (`opt/ruby-master`, `-fresh`) | Ruby 4.0.5 (Homebrew) |
|---|---|---|---|
| Optimization | `-O3`, PGO (`-fprofile-instr-use`), ThinLTO | `-O3 -fno-fast-math` | `-O3 -fno-fast-math` |
| Linking | static libpython in the executable | static libruby in the executable | `--enable-shared` (libruby.dylib) |
| Interpreter dispatch | computed gotos; tail-call interpreter not enabled (`_Py_TAIL_CALL_INTERP` undefined) | direct-threaded (computed gotos) | same |
| Stack protector | Apple clang default, `-fstack-protector` (level 1) | `-fstack-protector-strong` (added by Ruby's configure), `_FORTIFY_SOURCE=2` | same as master |
| Frame pointers | `-fno-omit-frame-pointer` | kept (the arm64 macOS ABI keeps them) | kept |
| Bignums | own implementation; pidigits program calls GMP through ctypes | GMP 6.3.0 linked | no GMP |
| Allocator | pymalloc for small objects, system malloc above | system malloc (Ruby's GC heap for object slots) | system malloc |
| Compiler | Apple clang 21.0.0 (configure calls it `gcc`) | Apple clang 21.0.0 | clang |

Neither build is a debug or devel build: `RUBY_DEVEL` is empty in `config.status`, and no
`RUBY_DEBUG` or check-mode define is set.

## CPython's PGO training set, and the Ruby equivalent we used

CPython's `make profile-opt` runs `PROFILE_TASK='-m test --pgo'` (`configure.ac`, line 2128),
which runs the 43 regression tests listed in
[`Lib/test/libregrtest/pgo.py`](https://github.com/python/cpython/blob/main/Lib/test/libregrtest/pgo.py):
`test_array`, `test_base64`, `test_bytes`, `test_collections`, `test_datetime`, `test_decimal`,
`test_hashlib`, `test_int`, `test_json`, `test_long`, `test_re`, `test_set`, `test_str`,
`test_struct`, `test_time` and 28 more. The file's own rule: tests that "exercise a commonly used C
extension module or type, or run some relatively typical Python code". Note that this set already
covers `json`, `re`, `hashlib`, `datetime` and `base64`, the modules our web workloads lean on.

For Ruby we mapped that list onto Ruby's own test suite, module for module
(`src/ruby-variants/train.sh`, each line carries the CPython test it stands for): core type tests
for Array, Hash, Set, String, M17N, transcoding, Regexp, Integer, Bignum, Float, Complex,
Rational, Math, pack, Struct, Data, Proc, Method, Enumerable, Enumerator, lazy enumerators, Fiber,
pattern matching, Marshal, sprintf, Time, plus the `date`, `json`, `digest`, `stringio`,
`strscan`, `zlib` and `pp` suites and `openssl/test_digest.rb` and `openssl/test_hmac.rb`.
Nothing from `web/`, `benchmarksgame/` or `awfy/` ran during training. We left out `uri` and
`erb`, which the web workloads use, because CPython's list has no `urllib` or `html` test either.

The run: 5,213 tests, 1,063,947 assertions, 0 failures, 40 s, in the interpreter (no JIT), as
CPython trains with its JIT off (`--enable-experimental-jit=yes-off`). The merged profile covers
27,407 functions.

Two training details mattered:

- `LLVM_PROFILE_FILE=%4m` (online merging into a pool of 4 files) raced under `test-all -j4`: 82
  "File exists" and "not compatible" errors, profiles silently dropped, and three tests failed only
  because the profiler printed to stderr. `%p` (one file per process, 1.6 GB of raw profiles,
  merged and deleted) gave a clean run with 0 failures. That is what `pgo.profdata` comes from.
- Profiles written during the build itself (miniruby generating sources) go to a scratch directory
  and are not merged.

**A caveat on representativeness:** the hottest functions in the profile are GC marking and
compaction (`gc_mark_and_move_internal`, `rb_gc_impl_mark_and_move`), because several of these
tests verify GC compaction. CPython's profile is likewise shaped by its test suite. A broader
alternative is Ruby's `make btest` or the ruby-bench suite; we did not build that variant.

We checked that the profile matches the use build: recompiling `regexec.c` from `build-pgo` with
the "no profile data" and "out of date" warnings turned back on prints neither.

## The builds

All from `src/ruby-variants/src`, a clean clone of `src/ruby-fresh` (master 8b26712bad), built
out of tree by `src/ruby-variants/build.sh <variant>` under `nice -n 10`, with the same configure
line as `upstream/fresh_master.sh` (YJIT, ZJIT, Homebrew OpenSSL 3, GMP, libyaml, libffi).
Each took about 2 to 3 minutes at `-j6`.

| Variant | Path | Flags on top of the `-fresh` configure line | Checksums (24) | btest |
|---|---|---|---|---|
| control | `opt/ruby-master-fresh` | none | 24 ok | |
| `lto` | `opt/ruby-master-lto` | `optflags+=-flto=thin`, `LDFLAGS=-flto=thin -Wl,-export_dynamic`, `rb_cv_symbol_prefix=_` | 24 ok | 2,162 pass |
| `pgo` | `opt/ruby-master-pgo` | lto plus `-fprofile-instr-use=src/ruby-variants/pgo.profdata` | 24 ok | 2,162 pass |
| `pgo-jemalloc` | `opt/ruby-master-pgo-jemalloc` | pgo plus `--with-jemalloc` (Homebrew jemalloc 5.4.0, dylib) | 24 ok | |
| `pgo-m2` | `opt/ruby-master-pgo-m2` | pgo plus `-mcpu=apple-m2` (C code only) | 24 ok | |
| `bigdiv` | `opt/ruby-master-bigdiv` | none; source copy `srcbd` with `research/bignum-short-quotient.patch` | 24 ok | |
| (training only) | `opt/ruby-master-pgo-gen` | `-fprofile-instr-generate`; do not time this one | | |

Each also loads `ripper`, `psych`, `socket`, `zlib`, `date`, `strscan` and `io/console`, so the
extension bundles bind to the LTO executable's symbols. `pgo-jemalloc` really runs jemalloc:
`MALLOC_CONF=stats_print:true` prints jemalloc 5.4.0's statistics at exit.

The `-flto` link needs `-Wl,-export_dynamic`. Ruby's C extensions are bundles linked with
`-bundle_loader ruby` and bind to symbols in the executable, and without that flag ld64's LTO may
internalize or drop functions no code in the executable calls. CPython's configure adds the same
flag on Darwin for the same reason. The Rust JIT code is a separate static library built with
`-C lto=thin -C opt-level=3`; it gets neither PGO nor `-mcpu`.

### Ruby's configure misdetects the symbol prefix under `-flto` (macOS)

The first LTO build failed at `linking miniruby` with 89 undefined `rb_yjit_*`/`rb_zjit_*`
symbols and `_coroutine_transfer`. Cause: configure finds the C symbol prefix by running
`$NM conftest.o` (`configure.ac`, line 4133), and `NM` is `nm --no-llvm-bc` (line 344). Under
`-flto` the test object is LLVM bitcode, which that `nm` skips, so configure records `NONE`
instead of `_`. Two things then break: `coroutine/arm64/Context.S` defines `coroutine_transfer`
without the underscore, and `defs/jit.mk` builds the Rust export list with `sed '/^rb_/p'`, which
matches nothing, so the partial link of the Rust JIT library exports no symbols at all
(`libruby.symbols` is 0 bytes). Passing `rb_cv_symbol_prefix=_` to configure fixes both. The
strip flags check also misfires (`-A -n` instead of `-S -x`); it affects only `make install-strip`.
Upstream has [Bug #21620](https://bugs.ruby-lang.org/issues/21620) for an earlier GCC LTO crash
(fixed in 2025). We filed this macOS one as [Bug #22830](https://bugs.ruby-lang.org/issues/22830) on December 26, 2026. PGO itself has an open, stalled
proposal: [Feature #19256](https://bugs.ruby-lang.org/issues/19256), status Feedback since 2022.
Ruby's build has no PGO or LTO switch, so the flags go in by hand as above.

## What the fair comparison is, per option

- **PGO+LTO (`pgo`): fair, and the like-for-like build.** Python is PGO+ThinLTO with a training set
  of its own regression tests. `pgo` is PGO+ThinLTO with the matching Ruby regression tests, the same
  compiler, the same flags style (`-fprofile-instr-*`), and no benchmark code in training. The
  measurement should compare it with `ruby-master-fresh` (same commit) to isolate the build effect,
  and with Python main as before. The Fullstaq Ruby maintainers guessed 3 to 5% for PGO+LTO on Ruby
  ([fullstaq-ruby/server-edition#5](https://github.com/fullstaq-ruby/server-edition/issues/5));
  we have no number of our own yet.
- **LTO alone (`lto`): fair.** Useful to split PGO's share from LTO's.
- **jemalloc (`pgo-jemalloc`): fair but report it as its own config.** It is a supported Ruby
  configure option, and Rails' generated Dockerfile turns jemalloc on for every new app
  (`LD_PRELOAD=/usr/local/lib/libjemalloc.so`,
  [Dockerfile.tt](https://github.com/rails/rails/blob/main/railties/lib/rails/generators/rails/app/templates/Dockerfile.tt)).
  An old ruby-core thread measured about 11% end to end on Rails Ruby Bench on Linux
  ([Feature #14718](https://bugs.ruby-lang.org/issues/14718)); macOS's system malloc is a different
  baseline. Python's counterpart would be `PYTHONMALLOC=malloc` plus jemalloc injected with
  `DYLD_INSERT_LIBRARIES`, though pymalloc already serves Python's small objects, so the
  counterpart matters less there. Measure Python that way too if the jemalloc row is published.
- **`-mcpu=apple-m2` (`pgo-m2`): borderline. Report it only alongside a Python built the same
  way.** Apple clang already targets `apple-m1` by default (`clang -###` shows
  `-target-cpu apple-m1`), and the M2 adds few instructions an interpreter uses, so expect little.
  Python was not built with it.
- **Stack protector: borderline, not built.** Ruby's configure picks `-fstack-protector-strong`;
  Python gets Apple clang's default level 1. Passing `stack_protector=-fstack-protector` to Ruby's
  configure would match them. It trades away some hardening for what is probably a small gain, so
  flag it if anyone builds it.
- **Python can also go faster by build options.** CPython main supports a tail-calling interpreter
  (`--with-tail-call-interp`, clang 19 or newer), which our Python build does not use. We must
  not weaken Python, and we should not pretend this option does not exist either. If Ruby gets
  every fair build option, the README should say Python has this one left.

**What production images use.** The official Docker `ruby` image builds with `--enable-shared`,
`--enable-yjit` where Rust is available, Ruby's default `-O3`, no jemalloc, and
`LDFLAGS='-Wl,-z,relro -Wl,-z,now'`
([docker-library/ruby Dockerfile](https://github.com/docker-library/ruby/blob/master/3.4/bookworm/Dockerfile)).
Rails' default Dockerfile starts from that image and adds jemalloc by `LD_PRELOAD`. We found no
public statement of Shopify's or GitHub's production compile flags; Shopify's posts describe YJIT
in production but not the build. So a PGO+LTO Ruby is better tuned than what most Ruby apps run,
the same way a PGO+LTO CPython from python.org is better tuned than many distro builds.

## pidigits: GMP's division path, not master

Master's pidigits took 11.1 s against 4.0.5's 6.3 s in `results/benchmarksgame.json`.

**Cause.** `bary_divmod_branch` in `bignum.c` sends any division whose dividend has more than
`GMP_DIV_DIGITS` (20) digits to `bary_divmod_gmp`, which builds four `mpz_t`s, imports both
operands, divides and exports the results. pidigits' hot step, `extract`, divides two
near-equal-size numbers of thousands of digits and gets a one-digit quotient. Ruby's own
schoolbook division does that in O(divisor length x quotient length), which here is one pass;
the GMP route pays for two imports and two exports first.

**Evidence** (`src/ruby-variants/bigops.rb`, `bigops2.rb`; microseconds per operation, machine busy,
read as ratios):

- Equal-size division with a small quotient: master with GMP 2.4 µs at 1,000 digits and 9.6 µs at
  5,000; Homebrew 4.0.5 without GMP 0.9 µs and 3.7 µs. Ruby 4.0.10 and 3.4.13 built with GMP
  (mise) take 12.1 and 10.9 µs at 5,000 digits, so the slow path is as old as Ruby's GMP support.
- GMP is a large win everywhere else: a 20,000-digit multiply takes 132 µs with GMP against 900 µs
  without, and a 20,000 by 10,000-digit division 128 µs against 2,549 µs.
- Multiplying a bignum by a small integer, pidigits' other operation, is the same either way.

**Patch** (`research/bignum-short-quotient.patch`, built as `ruby-master-bigdiv`): use GMP only
when the quotient is also longer than 20 digits.

```c
-    if (GMP_DIV_DIGITS < xn) {
+    if (GMP_DIV_DIGITS < xn && GMP_DIV_DIGITS < xn - yn) {
```

With it, small-quotient divisions run at the non-GMP speed (1.0 to 1.3 µs at 1,000 digits, about
4 µs at 5,000), the 20,000 by 10,000-digit division still takes the GMP path (126 µs), and
pidigits 10000 prints the same output as Python (md5 `5b185f9a67a426baf78aa3bbb5baf8df`).
Indicative only: two interleaved rounds of pidigits 5000 ran 2.1 s patched, 2.3 s on Homebrew
4.0.5 and 3.8 s on master with GMP.

**What this means for the comparison.** The 11.1 s row measures a build choice. Three fair ways
forward, in order of preference: (a) report `ruby-master-bigdiv` and send the patch upstream (it
is a fix any Ruby could ship); (b) build master `--without-gmp` like Homebrew and lose GMP's big
multiplies, which pidigits barely uses; (c) keep GMP and say why the row is slow. None of these
closes the gap to Python's 0.57 s, which comes from the Python program calling GMP's `mpz`
functions directly, in place, through ctypes. Ruby's fair counterpart to that is a program using
a GMP binding, which is outside the standard library and outside this lane.

## How to run (for the measurement agent)

Add these to `CONFIGS` in `bench/run.py` (paths relative to `OPT`). Compare against
`ruby-master-fresh`, the same commit, not `ruby-master` (3732ab9a9f).

```python
RF  = os.path.join(OPT, "ruby-master-fresh", "bin", "ruby")
RL  = os.path.join(OPT, "ruby-master-lto", "bin", "ruby")
RP  = os.path.join(OPT, "ruby-master-pgo", "bin", "ruby")
RPJ = os.path.join(OPT, "ruby-master-pgo-jemalloc", "bin", "ruby")
RPM = os.path.join(OPT, "ruby-master-pgo-m2", "bin", "ruby")
RBD = os.path.join(OPT, "ruby-master-bigdiv", "bin", "ruby")
"ruby-fresh-yjit":        {"lang": "ruby", "cmd": [RF, "--yjit"]},
"ruby-fresh-zjit":        {"lang": "ruby", "cmd": [RF, "--zjit"]},
"ruby-lto-yjit":          {"lang": "ruby", "cmd": [RL, "--yjit"]},
"ruby-lto-zjit":          {"lang": "ruby", "cmd": [RL, "--zjit"]},
"ruby-pgo":               {"lang": "ruby", "cmd": [RP]},
"ruby-pgo-yjit":          {"lang": "ruby", "cmd": [RP, "--yjit"]},
"ruby-pgo-zjit":          {"lang": "ruby", "cmd": [RP, "--zjit"]},
"ruby-pgo-jemalloc-yjit": {"lang": "ruby", "cmd": [RPJ, "--yjit"]},
"ruby-pgo-jemalloc-zjit": {"lang": "ruby", "cmd": [RPJ, "--zjit"]},
"ruby-pgo-m2-zjit":       {"lang": "ruby", "cmd": [RPM, "--zjit"]},   # borderline, see above
```

For the Benchmarks Game, run pidigits with `ruby-master-bigdiv` beside `ruby-master-fresh`.
To rebuild: `src/ruby-variants/build.sh pgo-gen && src/ruby-variants/train.sh &&
src/ruby-variants/build.sh pgo` (about 7 minutes); `src/ruby-variants/check.sh <ruby>` repeats
the checksum check.

## Ruby 4.1.0

Not released as of December 22, 2026. Ruby 4.0.0 shipped on December 25, 2025
([announcement](https://www.ruby-lang.org/en/news/2025/12/25/ruby-4-0-0-released/)), and every
x.y.0 since 2.1 has shipped on December 25, so 4.1.0 is expected on December 25, 2026; we found no
announcement fixing the date. `4.1.0-preview2` is installed through mise
(`ruby 4.1.0preview2 (2026-12-08 master 30054fe83a)`), and the
[4.1.0 NEWS](https://docs.ruby-lang.org/en/master/NEWS_md.html) is published. When 4.1.0 ships,
`build.sh` builds it unchanged from a release tarball's source.

## PGO and LTO on Rails benchmarks (December 25 and 26, 2026)

Script: `research/patch-bench/headline_pgo.sh run 6`, output in
`research/patch-bench/out/headline-pgo/` (rounds 1 and 2 on the evening of December 25, rounds 3
to 6 overnight). Five Rails-shaped ruby-bench benchmarks (railsbench, lobsters, erubi-rails,
shipit, activerecord), each on `ruby-master-fresh` (-O3), `ruby-master-lto` (ThinLTO) and
`ruby-master-pgo` (PGO+ThinLTO), all from master 8b26712bad, in interpreter, YJIT and ZJIT modes.
Each run is the benchmark's own harness: "Average of last 20, non-warmup iters". Builds run back
to back within each benchmark and mode, in reversed order on even rounds. Quiet gate 4.5;
one-minute load at job start ran 2.1 to 4.4 in rounds 1 and 2 and 1.2 to 2.5 overnight.

The PGO profile comes from 5,213 tests of Ruby's own `test-all`, chosen to mirror CPython's PGO test list (see "CPython's PGO training set" above). It contains no Rails code and no benchmark.

**PGO+LTO runs Rails benchmarks 8 to 10% faster than -O3.** Ratios are -O3 time over build time,
computed within each round, geometric mean of 30 (5 benchmarks x 6 rounds):

| Mode | LTO only vs -O3 | PGO+LTO vs -O3 | PGO+LTO vs LTO |
|---|---|---|---|
| interpreter | 1.02x (faster in 22 of 30) | 1.08x (29 of 30) | 1.06x (29 of 30) |
| YJIT | 1.03x (24 of 30) | 1.08x (25 of 30) | 1.06x (25 of 30) |
| ZJIT | 1.04x (25 of 30) | 1.10x (28 of 30) | 1.07x (27 of 30) |

**LTO alone gives 2 to 4%; most of the gain comes from PGO.**

PGO+LTO against -O3 per benchmark, geometric mean of 6 rounds:

| Benchmark | interpreter | YJIT | ZJIT |
|---|---|---|---|
| railsbench | 1.08x | 1.13x | 1.16x |
| lobsters | 1.06x | 1.10x | 1.10x |
| erubi-rails | 1.13x | 1.17x | 1.10x |
| shipit | 1.08x | 0.95x | 1.12x |
| activerecord | 1.03x | 1.08x | 1.04x |

**shipit under YJIT is the one case where PGO+LTO is slower** (0.95x; 1.01x in rounds 3 to 6
alone). The quieter overnight rounds 3 to 6 give the same picture: 1.07x, 1.10x and 1.11x, with
PGO+LTO faster in 20, 18 and 20 of 20.

**Rounds 2 and 6 ran 30 to 45% slower than the others for every build** (railsbench interpreter on
-O3: 960, 1,361, 954, 920, 913 and 1,329 ms), with no thermal warning recorded and with load no
higher than in the other rounds. Rounds 2 and 4 used the same reversed build order, so the order is
not the cause. Since all three builds of a benchmark and mode run back to back, ratios within a
round are unaffected, which is why the tables use within-round ratios.

Raw values are in `progress.txt`.
