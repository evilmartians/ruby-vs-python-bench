# pidigits and GMP: why a Ruby built with GMP is slower, and a fix

Checked from scratch on 2026-12-22, Ruby master 8b26712bad, GMP 6.3.0 (Homebrew), Apple
arm64. Costs are instructions retired from `/usr/bin/time -l`, because the machine was shared
with other benchmark jobs (load average 20 to 65 all afternoon, on 10 cores). Wall-clock numbers at the end
carry their load.

## Verdict

The claim holds, with one correction to the fix.

- **A GMP build spends twice the instructions on pidigits that a build without GMP spends.**
  pidigits 5000: 27.8 G instructions on master with GMP, 12.2 G with the GMP division path off,
  14.6 G on Homebrew 4.0.5 (no GMP). Ruby 4.0.10 and 3.4.13 built with GMP (mise) take 27.8 G and
  27.8 G. The code path dates from 2013, so older releases built with GMP should match; I only
  measured these two.
- **The cost is in converting numbers to and from GMP, not in GMP's division.** A profile of
  master on pidigits 8000 puts 58% of the main thread's samples in `__gmpz_import` and
  `__gmpz_export` (1,936 of about 3,310); GMP's own arithmetic (`__gmpn_*`) is about 2%.
- **The conversion is slow because GMP copies byte by byte.** `mpz_import` and `mpz_export` have
  a fast path only when the word size equals the limb size. Ruby passes 4-byte BDIGITs and GMP's
  limbs are 8 bytes, so every conversion takes the generic loop in `mpz/import.c`, which shifts
  in one byte per iteration.
- **The earlier one-line patch fixes pidigits but slows some divisions by up to 2x.** It sends
  divisions with a quotient of 20 BDIGITs or less to Ruby's schoolbook code. That code is already
  slower than master's GMP route once the quotient passes about 10 BDIGITs: 5,200 digits by
  5,000 digits (quotient 21 BDIGITs) costs 217 k instructions patched against 111 k on master.
- **A better fix packs two BDIGITs into each limb.** `bignum-gmp-limb-copy.patch` replaces
  `mpz_import`/`mpz_export` with `mpz_limbs_write`/`mpz_limbs_read` and a two-word pack, when
  BDIGITs are half a limb (every common 64-bit platform). It leaves the GMP threshold alone.
  pidigits 5000 drops to 8.4 G instructions, 3.3x less than master and 1.45x less than a build
  without GMP. No division in the matrix below gets more expensive than on master, and big
  multiplications get up to 2.2x cheaper as a side effect.

## The code path

`bignum.c` (8b26712bad):

- `bary_divmod_branch` sends every division whose dividend has more than `GMP_DIV_DIGITS` (20)
  BDIGITs to `bary_divmod_gmp`. It looks only at the dividend length. This rule dates from
  b1b395911c (akr, 2013-09-04, "bignum.c (GMP_DIV_DIGITS): New macro") and has not changed.
- `bary_divmod_gmp` does `mpz_init` x4, `bdigits_to_mpz` x2, `mpz_fdiv_qr`, `bdigits_from_mpz`
  x2, `mpz_clear` x4. `Integer#/` asks for both quotient and remainder (`bigdivmod` needs the
  remainder for floor rounding), so both are exported.
- `bdigits_to_mpz`/`bdigits_from_mpz` (extracted in 076f24c227, 2020) call
  `mpz_import(mp, len, -1, sizeof(BDIGIT), 0, nails, digits)`. BDIGIT is `unsigned int` on
  arm64 and x86-64 (`internal/bignum.h`), and `mp_limb_t` is 64 bits.
- GMP's `mpz_import` (`mpz/import.c`) takes `MPN_COPY` only for
  `order == -1 && size == sizeof(mp_limb_t) && endian == HOST_ENDIAN && aligned`. Otherwise it
  runs the `ACCUMULATE(8)` loop, one byte per step. `mpz_export` mirrors it.
- The same two helpers serve `bary_mul_gmp` (products of 20+ BDIGITs), `big2str_gmp`,
  `str2big_gmp` and `bary_powm_gmp`, so they pay the same per-byte cost.

pidigits (the Benchmarks Game Ruby #1 program, `benchmarksgame/programs/pidigits-ruby-1.rb`)
never reduces its state, so `q`, `r`, `s`, `t` grow to tens of thousands of digits. Its
multiplications are bignum by small integer (native `bary_short_mul`, no GMP). Its divisions,
`(q*j + r) / (s*j + t)`, divide two numbers of nearly the same length and get a one-digit
quotient. Each one pays two imports and two exports of the full operands for a division that is
a single pass.

## Whole program: pidigits 5000

Instructions retired, one run each (counts repeat within 0.5%).

| Build | GMP | Instructions |
|---|---|---:|
| master 8b26712bad (`opt/ruby-master-fresh`) | yes | 27.83 G |
| Ruby 4.0.10 (mise) | yes | 27.81 G |
| Ruby 3.4.13 (mise) | yes | 27.85 G |
| Homebrew Ruby 4.0.5 | no | 14.59 G |
| master + one-line quotient patch (`opt/ruby-master-bigdiv`) | yes | 12.33 G |
| experiment build, GMP division off (`RB_GMPDIV_MODE=4`) | yes, unused for division | 12.20 G |
| experiment build, limb copy (`RB_GMPCONV_FAST=1`) | yes | 8.41 G |
| limb-copy patch, installed (`opt/ruby-master-gmpconv`) | yes | 8.60 G |

The experiment build runs as miniruby, which skips RubyGems; that is the 0.2 G gap between its
8.41 G and the installed patch build's 8.60 G. At N=10000: master 115.9 G, patched 32.7 G,
Homebrew 4.0.5 58.6 G.

All builds print the same 10,000 digits as Python (md5 `5b185f9a67a426baf78aa3bbb5baf8df`).

## Division matrix

Instructions per `x / y`, experiment build (`src/ruby-pidigits-gmp`, one binary with the
policy chosen by environment variables, see "How this was measured"). Sizes in decimal digits;
`xn`, `yn`, `qn` in 32-bit BDIGITs. "native" runs `bary_divmod_normal`, the function a
`--without-gmp` build uses for every division. "one-line" is the earlier patch (GMP only when
`xn - yn > 20`). "limb copy" is the proposed patch. Full table: `matrix-exp.tsv`.

| x digits / y digits | yn | qn | master | native | one-line | limb copy |
|---|---:|---:|---:|---:|---:|---:|
| 200 / 199 | 21 | 1 | 7,635 | 2,811 | 2,816 | 4,379 |
| 1,000 / 999 | 104 | 1 | 21,416 | 6,662 | 6,685 | 6,188 |
| 5,000 / 4,999 | 519 | 2 | 90,189 | 26,905 | 27,038 | 14,298 |
| 20,000 / 19,999 | 2,077 | 1 | 338,961 | 96,888 | 96,687 | 37,174 |
| 100,000 / 99,999 | 10,382 | 1 | 1,669,216 | 459,365 | 464,532 | 162,175 |
| 1,100 / 1,000 | 104 | 12 | 25,589 | 27,694 | 27,608 | 8,808 |
| 5,100 / 5,000 | 520 | 11 | 99,766 | 109,529 | 109,531 | 23,040 |
| 5,200 / 5,000 | 520 | 21 | 111,114 | 216,907 | 216,984 | 32,999 |
| 50,100 / 50,000 | 5,191 | 11 | 918,042 | 1,294,411 | 1,287,053 | 163,175 |
| 50,200 / 50,000 | 5,191 | 22 | 1,005,700 | 2,072,244 | 1,003,821 | 249,260 |
| 7,000 / 5,000 | 520 | 208 | 248,813 | 2,263,485 | 246,021 | 152,483 |
| 10,000 / 5,000 | 520 | 520 | 486,562 | 5,667,041 | 486,695 | 365,869 |
| 20,000 / 10,000 | 1,039 | 1,039 | 1,354,991 | 21,399,310 | 1,322,502 | 1,072,896 |
| 100,000 / 50,000 | 5,191 | 5,192 | 11,279,987 | 471,333,360 | 11,487,717 | 10,350,202 |
| 200,000 / 100,000 | 10,382 | 10,382 | 26,714,478 | 2,227,761,005 | 26,356,102 | 24,074,435 |
| 100,000 / 30 | 4 | 10,379 | 1,303,519 | 1,125,414 | 1,296,905 | 268,704 |
| 100,000 / 190 | 20 | 10,363 | 1,720,219 | 4,920,349 | 1,713,286 | 679,987 |
| 100,000 / 1,000 | 104 | 10,279 | 3,287,196 | 20,382,300 | 3,217,797 | 2,176,471 |

What the matrix shows:

- **GMP is the right choice for long quotients.** At 100,000 by 50,000 digits, native division
  costs 42x more than GMP. Any rule that keeps GMP there is fine; both patches do.
- **Native division loses to master already at a quotient of about 11 BDIGITs.** The one-line
  patch keeps native division up to 20, so it is 1.1x to 2x slower than master between 11 and 21
  (5,100/5,000, 5,200/5,000, 50,100/50,000). If a quotient threshold were the fix, the
  break-even for divisors over 100 BDIGITs lies between 3 and 11 (native wins at 3, loses at 11),
  not at 20. For short divisors (21 to 84 BDIGITs) native still roughly ties master at 11.
- **With the limb copy, GMP beats native division at every size above about 100 BDIGITs, even
  for a one-digit quotient.** GMP's division runs on 64-bit limbs in assembly, so once the copy
  is linear and cheap it wins.
- **The one place native division still wins is a tiny quotient on a short number.** At 21 to
  about 90 BDIGITs with a quotient of 1 or 2 BDIGITs, native costs 2.8 k to 5.5 k instructions and
  the limb-copy GMP route 4.4 k to 5.6 k (`matrix-small.tsv`). That is GMP's fixed cost per call
  (four `mpz_t`s, allocation). The limb copy still beats master there by 1.7x to 3x. Raising
  `GMP_DIV_DIGITS` for tiny quotients could take the last 1.5 k, but it is a separate tuning
  question and I left it out of the patch.

Other GMP paths with the limb copy (`opmatrix-exp.txt`, instructions per operation):

| Operation | import/export | limb copy |
|---|---:|---:|
| 300 x 300 digits | 11,774 | 5,434 |
| 1,000 x 1,000 digits | 39,828 | 18,963 |
| 20,000 x 20,000 digits | 1,589,390 | 1,164,432 |
| 200,000 x 200,000 digits | 23,686,338 | 19,707,922 |
| `to_s`, 1,000 digits | 46,749 | 41,638 |
| `to_s`, 20,000 digits | 2,934,913 | 2,867,020 |
| `pow(65537, m)`, 1,000 digits | 682,957 | 635,038 |

## The patch

`bignum-gmp-limb-copy.patch`, against 8b26712bad, `bignum.c` only. When
`__GNU_MP_VERSION >= 6 && GMP_NAIL_BITS == 0 && SIZEOF_BDIGIT * 2 * CHAR_BIT == GMP_LIMB_BITS`:

- `bdigits_to_mpz` gets a limb buffer from `mpz_limbs_write`, fills limb `i` with
  `digits[2i] | digits[2i+1] << BITSPERDIG` (plus the odd last digit) and calls
  `mpz_limbs_finish`, which normalizes the size.
- `bdigits_from_mpz` reads `mpz_limbs_read`, writes two BDIGITs per limb and drops the top half
  of the last limb when it is zero, so it returns the same count `mpz_export` returned.

The pack uses shifts, not `memcpy`, so it is correct on big-endian hosts too. Other layouts
(BDIGIT as wide as a limb, GMP 5, nails) keep `mpz_import`/`mpz_export`. `mpz_limbs_*` arrived in
GMP 6.0 (2014).

Correctness: test/ruby/test_bignum.rb, test_integer.rb and test_integer_comb.rb on the patched
build (`make test-all`): 161 tests, 1,513,752 assertions, 0 failures, 0 errors, 1 skip
(`test-all-patched.log`). A randomized check of `/`, `%`, `divmod`, `*`, square, `to_s(7)`,
`pow(e, m)` and `Integer.sqrt` on 3,000 random pairs up to 4,000 digits, signs mixed, prints
output identical to Homebrew 4.0.5 (no GMP) under every policy of the experiment build.

## Existing upstream reports

- **Feature #12497, "GMP version of divmod may be slower"** (Yusuke Endoh, 2016-06-16). Same
  observation on the same benchmark: pidigits 10000 took 5.9 s with GMP division and 3.2 s with
  it removed. The proposed patch removed the GMP branch from `bary_divmod_branch` entirely.
  Shyouhei Urabe assigned it to akr on 2016-08-10 ([ruby-core:76808]). Search-engine snapshots
  show it still open with no fix. It did not name the cause. I could not read the ticket page
  itself (bugs.ruby-lang.org refuses automated clients), so check its latest notes before
  posting.
- No PR on github.com/ruby/ruby touches the conversion. Related: #2807 (mrkn, 2020, WIP, open)
  would store Bignums as `mpz_t` and remove conversion altogether. #20012 (hsbt, open) edits the
  same `if` in `bary_divmod_branch` to keep huge numbers away from GMP on LLP64; this patch does
  not touch that line, so they do not conflict. #10270 (tompng, 2024, closed) added
  Newton-Raphson division for builds without GMP.

## Who builds Ruby with GMP

`configure` uses GMP whenever it finds `gmp.h` and libgmp, so it depends on the build machine.

- **Homebrew's `ruby` formula passes `--without-gmp`**, so Homebrew users are not affected.
- **The official Docker images link GMP.** `docker-library/ruby`'s `Dockerfile.template`
  installs `libgmp-dev` (Debian) or `gmp-dev` (Alpine) before `./configure` and keeps the
  library at run time.
- **Debian and Ubuntu packages link GMP**: `ruby3.3`'s `debian/control` build-depends on
  `libgmp-dev`.
- **ruby-build (rbenv, and mise by default) links Homebrew's GMP on macOS when it is
  installed**: `use_homebrew_gmp` adds `--with-gmp-dir`. That is why the mise rubies here have
  GMP.

So most Linux production Rubies (Docker, distro packages) and many macOS developer Rubies run
the slow path. Only programs that divide or multiply numbers past 20 BDIGITs (about 190
decimal digits) notice it.

## Wall clock

pidigits 10000, five interleaved rounds (`wallclock.sh`, raw rows in `wallclock-10000.tsv`).
The machine was shared with other jobs: 10 cores, 5-minute load average 54 to 65 throughout.
Read the ratios, not the absolute times.

| Build | Median | Runs (s) |
|---|---:|---|
| master with GMP (`ruby-master-fresh`) | 11.57 s | 11.83 13.16 11.35 11.49 11.57 |
| master + limb-copy patch (`ruby-master-gmpconv`) | 5.12 s | 5.81 5.08 5.80 5.12 4.97 |
| master + one-line patch (`ruby-master-bigdiv`) | 6.31 s | 6.31 6.06 6.81 6.31 6.08 |
| Homebrew 4.0.5, no GMP | 6.72 s | 6.82 6.49 6.97 6.72 6.60 |

The site's 11.1 s (master) and 6.3 s (4.0.5) match this. The wall-clock gain (2.3x) is smaller than
the instruction gain (3.5x at N=10000) because the rest of pidigits' time is allocation and GC
of the growing bignums.

The bug report's snippet (100,000 divisions of 5,000 by 5,000 digits), three runs each, same
load: master 0.74 to 0.80 s, patched 0.12 to 0.19 s, Homebrew 4.0.5 0.18 to 0.28 s.

## How this was measured

- `divcost.rb X Y N` divides an X-digit by a Y-digit number N times; `icount.sh` runs it with N
  and with 0 (three runs each, minimum) and prints instructions per division.
  `matrix.sh RUBY "label:ENV;ENV ..." sizes.txt` loops that over sizes and policies.
  `opcost.rb`/`opmatrix.sh` do the same for multiply, `to_s` and `pow`.
- The experiment build is `src/ruby-pidigits-gmp` (8b26712bad copy with `experiment-knobs.patch`, build in
  `src/ruby-pidigits-gmp-builds/exp`, miniruby). Its `bignum.c` reads `RB_GMPDIV_MODE`
  (0 master rule, 1 one-line patch, 4 never GMP), `RB_GMPDIV_K` and `RB_GMPCONV_FAST` (limb copy)
  once per process. It exists only to compare policies in one binary.
- The proposed patch is applied alone in `src/ruby-pidigits-gmp-patch`, built with the
  configure line of `upstream/fresh_master.sh` into `opt/ruby-master-gmpconv`
  (build dir `src/ruby-pidigits-gmp-builds/patch`).
- `repro.rb` is the short script for the bug report.

## Tests for the limb copy (2026-12-22, evening)

A reviewer asked for tests. `patches/ruby/5-bignum-gmp-limb-copy.patch` is now one
`git format-patch` commit with `bignum.c` (unchanged) and nine new tests in
`test/ruby/test_bignum.rb`. The copy in this folder, `bignum-gmp-limb-copy.patch`, is still
`bignum.c` only.

Every test crosses the GMP thresholds (20 BDIGITs, `GMP_DIGITS` in the test) and checks GMP's
answer against one computed without GMP: products built from factors under 20 BDIGITs
(`mul_by_parts`, which bignum.c multiplies with `bary_short_mul`), shifts, and digit strings
read six digits at a time. Operands are built with shifts only (`bdigits_int`), with a zero in
every fifth BDIGIT. `BITSPERDIG` comes from `Bug::Bignum` (`-test-/bignum`), as in
`test/-ext-/bignum`; my first version derived it from `Integer#size`, which counts bytes in use,
not BDIGITs, so the tests ran below the thresholds and passed under a broken patch. The mutation
runs below caught that.

- `test_mul_gmp_bdigit_counts`: every pair of lengths 19 to 26 BDIGITs, top BDIGIT 1 or max,
  so products have odd and even counts; also squares and a negative factor.
- `test_mul_gmp_shift`: `x * 2**s == x << s` for 20 to 23 BDIGITs, top BDIGIT 1, 2**31 or max,
  `s` at bit 0, 1 or 31 of a BDIGIT; products end on either half of a limb.
- `test_sq_gmp_power_of_two`: `(2**s)**2`, `(2**s - 1)**2`, `(2**s + 1)**2` in half-BDIGIT steps
  across the threshold. Results whose top limb has its low half zero and high half set.
- `test_mul_gmp_large`: two operands over 10,000 BDIGITs (the `rb_nogvl` branch), both odd.
- `test_divmod_gmp_threshold`: dividends of 18 to 23 BDIGITs (both sides of `GMP_DIV_DIGITS`),
  divisors of 2, 3, half, n-1 and n BDIGITs, all sign combinations; checks `divmod`, `/`, `%`,
  `remainder` and `q*y + r == x` with `0 <= r < y`.
- `test_divmod_gmp_bdigit_counts`: 41 to 44 by 21 to 26 BDIGITs, plus 3001/1001, 3000/999,
  3001/1000.
- `test_divmod_gmp_exact`: zero remainders, a remainder of 1 and of `y - 1`, from dividends built
  as `q * y`, signed.
- `test_to_s_gmp_bdigit_counts`: decimal strings of 182 to 268 digits (pi digits, `10**k`,
  `10**k - 1`) through `to_s`, `to_i` and `Integer()`, signed; bases 7 and 36 over the same bit
  range.
- `test_pow_gmp_modulus`: `pow(e, m)` with `m = 2**(32k) + 1`, where every answer is known:
  `2**e`, `m - 1`, `1`, and `0` for a base that reduces to zero (a one-BDIGIT zero going in, a
  zero coming out); negative modulus.

Results, `make test-all TESTS="ruby/test_bignum.rb ruby/test_integer.rb ruby/test_integer_comb.rb"`:

| Build | Tests | Assertions | Failures | Errors | Skips |
|---|---:|---:|---:|---:|---:|
| patched (`src/ruby-pidigits-gmp-builds/patch`) | 170 | 1,519,021 | 0 | 0 | 1 |
| stock master 8b26712bad with GMP (`src/ruby-fresh`, same test files) | 170 | 1,519,021 | 0 | 0 | 1 |

Logs: `test-all-patched-with-tests.log`, `test-all-stock-with-tests.log`. The new tests add 9
tests and 5,269 assertions to the earlier 161 and 1,513,752.

Mutation check: I broke the patch five ways, rebuilt, and ran the new tests and the old suite
(the original `test_bignum.rb` plus `test_integer.rb` and `test_integer_comb.rb`). The patch was
restored and rebuilt after each; the runs above are on the restored build.

| Mutation | New tests | Old suite |
|---|---|---|
| M1 `bdigits_to_mpz` odd tail reads `digits[len-2]` | 9 of 9 fail | crashes (SIGFPE) |
| M2 `bdigits_from_mpz` tests the low half of the top limb | 6 of 9 fail, 1 crashes, 2 pass | crashes (`[BUG]` marking T_NONE) |
| M3 `bdigits_from_mpz` never drops a zero top half | 5 of 9 fail or error, 1 crashes, 3 pass | 2 failures (`test_digits` in TestBignum and TestInteger) |
| M4 `bdigits_from_mpz` skips the odd last BDIGIT | 9 of 9 fail | hangs in `TestInteger#test_square_root` (killed) |
| M7 `bdigits_from_mpz` odd tail takes the high half | 9 of 9 fail | not run |

The old suite notices each one only as a crash, a hang, or a mismatch in `Integer#digits`. The new
tests fail with an assertion naming the operand lengths, for example
`20 BDIGITs, top BDIGIT 1, shift 640` (M2) and `20 x 21 BDIGITs, top BDIGITs 4294967295, 1` (M3).
No wall-clock timing was done for this round.

## benchmark-driver timings on a quiet-gated machine (December 23, 2026)

New benchmark files: `benchmark/bignum_gmp_divmod.yml`, added to the patch commit
(`patches/ruby/5-bignum-gmp-limb-copy.patch` regenerated, worktree `src/ruby-bignum-gmp`, branch
`bignum-gmp-limb-copy`; `bignum.c` and the tests unchanged), and `patches/ruby/5-bignum-gmp-limb-copy.pidigits.yml`
(attachment: the `so_pidigits.rb` program, 10,000 digits into a String, `loop_count: 1`).
New build: `opt/ruby-master-nogmp` (8b26712bad, `-O3`, configure line of `ruby-master-fresh` plus
`--without-gmp`, `research/patch-bench/build2.sh`). `opt/ruby-master-gmpconv` was reused: its
install (14:32) came from the `bignum.c` of `bignum-gmp-limb-copy.patch` (13:36), identical to
the `bignum.c` hunks of the current patch.

`research/patch-bench/time_rest.sh` (three-way) and `time_big_ossl.sh` (two-way, earlier):
benchmark-driver 0.17.0, 5 runs, median, interpreter, each run started after the 1-minute load
stayed under 3 for three checks 30 s apart. Outputs `research/patch-bench/out/time-bignum-divmod-3way.md`,
`time-pidigits-3way.md` (load at the starts 1.5 to 2.8), and the two-way `time-bignum-divmod.md`,
`time-pidigits.md`, which agree within 2%.

| | master with GMP | patched | master `--without-gmp` |
|---|---:|---:|---:|
| pidigits 10000 | 10.9 s | 4.57 s (2.38x) | 5.68 s |
| `x / y` 5,000 / 5,000 digits | 6.56 µs | 0.93 µs (7.0x) | 1.70 µs |
| `x.divmod(y)` same | 6.57 µs | 0.97 µs | 1.70 µs |
| `x / y` 5,000 / 4,800 | 7.87 µs | 2.27 µs (3.5x) | 15.7 µs |
| `x / y` 100,000 / 50,000 | 685 µs | 587 µs (1.17x) | 42,500 µs |
| `x * y` 1,000 x 1,000 | 2.54 µs | 0.96 µs (2.6x) | 7.90 µs |
| `to_s` 5,000 digits | 27.9 µs | 26.4 µs (1.06x) | 169 µs |

- pidigits 10000 on master is 10.9 s quiet (the 11.3 s in the README was measured under load),
  4.57 s patched; patched GMP now beats no GMP (5.68 s).
- Linux x86_64 is still unmeasured; the issue text says so. BDIGIT is 32-bit on every 64-bit
  platform (`internal/bignum.h`), so the same `mpz_import` byte loop applies there.
- Filled into `patches/ruby/5-bignum-gmp-limb-copy.issue.md`.
