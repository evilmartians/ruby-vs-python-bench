Note for Feature #12497 ("GMP version of divmod may be slower"), with a patch attached.

ruby -v: ruby 4.1.0dev (2026-12-21T19:49:49Z master 8b26712bad) +PRISM [arm64-darwin25], GMP 6.3.0

I think I found the cause of this. The time goes to converting numbers to and from GMP, not to GMP's division. On pidigits 8000, `__gmpz_import` and `__gmpz_export` take 58% of the samples. GMP's own `mpn` functions take about 2%.

The cause is the word size we pass. `bdigits_to_mpz` calls `mpz_import` with `sizeof(BDIGIT)`, which is 4 bytes. A GMP limb is 8 bytes on 64-bit platforms. `mpz_import` has a fast path only when the word size equals the limb size. Otherwise it shifts the number in one byte at a time. `mpz_export` does the same on the way out. `bary_mul_gmp`, `big2str_gmp`, `str2big_gmp` and `bary_powm_gmp` use the same two helpers.

pidigits makes this visible. It divides two numbers of nearly the same length and gets a one-digit quotient. The division is one pass, but `bary_divmod_gmp` first imports both operands and then exports the quotient and the remainder.

### The patch

When a BDIGIT is half a limb, the patch packs two BDIGITs into each limb with `mpz_limbs_write`, and unpacks them with `mpz_limbs_read`. It uses shifts, so byte order does not matter. Other layouts (BDIGIT as wide as a limb, nails, GMP before 6.0) keep `mpz_import` and `mpz_export`. The GMP thresholds do not change.

I also tried sending short quotients to `bary_divmod_normal`. That fixes pidigits, but our schoolbook division is already slower than master's GMP route once the quotient is longer than about 10 BDIGITs. Some divisions became up to 2x slower, so I fixed the conversion instead.

### Numbers

Time per operation from benchmark-driver, median of 5 runs, interpreter. Three `-O3` builds of master 8b26712bad: with GMP 6.3.0, with GMP and this patch, and `--without-gmp`. macOS arm64 (M2 Pro). The machine was shared: each run started once the 1-minute load average had stayed under 3 for a minute, and it read 1.5 to 2.8 at the starts. `benchmark/bignum_gmp_divmod.yml` is in the patch; `pidigits.yml` is attached (the program of `benchmark/so_pidigits.rb`, 10,000 digits, writing to a String).

| | master with GMP | patched | master without GMP |
|---|---:|---:|---:|
| pidigits 10000 | 10.9 s | 4.57 s (2.38x) | 5.68 s |
| `x / y`, 5,000 / 5,000 digits | 6.56 µs | 0.93 µs (7.0x) | 1.70 µs |
| `x.divmod(y)`, same | 6.57 µs | 0.97 µs (6.8x) | 1.70 µs |
| `x / y`, 5,000 / 4,800 digits | 7.87 µs | 2.27 µs (3.5x) | 15.7 µs |
| `x / y`, 100,000 / 50,000 digits | 685 µs | 587 µs (1.17x) | 42,500 µs |
| `x * y`, 1,000 by 1,000 digits | 2.54 µs | 0.96 µs (2.6x) | 7.90 µs |
| `x.to_s`, 5,000 digits | 27.9 µs | 26.4 µs (1.06x) | 169 µs |

With the patch, pidigits is faster with GMP than without it. Not measured: Linux x86_64. A Linux build has the same 32-bit BDIGIT and 64-bit limb, so I expect the same conversion path, but I have no numbers for it.

```ruby
x = 7**5917 % 10**5000 + 10**4999   # 5000 digits
y = x / 3 + 12345                   # same length, quotient 2 or 3
100_000.times { x / y }
```

Supplementary: instructions retired (`/usr/bin/time -l`, macOS arm64).

| | master with GMP | master, GMP division disabled | patched |
|---|---:|---:|---:|
| pidigits 5000, whole program | 27.8 G | 12.2 G | 8.6 G |
| `x / y`, 5,000 / 4,999 digits | 90,189 | 26,905 | 14,298 |
| `x / y`, 100,000 / 99,999 digits | 1,669,216 | 459,365 | 162,175 |
| `x / y`, 5,200 / 5,000 digits | 111,114 | 216,907 | 32,999 |
| `x / y`, 100,000 / 50,000 digits | 11,279,987 | 471,333,360 | 10,350,202 |

The "GMP division disabled" column and the per-division rows come from one test build that selects the division policy at run time. Its limb-copy policy is the patch's conversion code. Ruby 4.0.10 and 3.4.13 built with GMP also take 27.8 G on pidigits 5000. Ruby 4.0.5 built without GMP takes 14.6 G.

No division I measured got more expensive than on master. Large multiplications also get cheaper: 1,000 by 1,000 digits goes from 39,828 to 18,963 instructions. One case is still slower than without GMP: a quotient of one or two BDIGITs from a number under about 90 BDIGITs. There the fixed cost of a GMP call (four `mpz_t`s) dominates. The patch makes it 1.7x to 3x cheaper than today. Tuning `GMP_DIV_DIGITS` for it could be a separate change.

### Behaviour changes

None in results. The new path runs only with GMP 6.0 or later, no nails, and a BDIGIT half the size of a limb. Every other build keeps the current code.

### Tests

The patch adds 9 tests to `test/ruby/test_bignum.rb`. Each crosses the GMP thresholds and checks GMP's answer against one computed without GMP (products of factors under 20 BDIGITs, shifts, digit strings read in pieces):

- products with odd and even BDIGIT counts, squares, shifts that end on either half of a limb, and two operands over 10,000 BDIGITs;
- results whose top limb has a zero low half or a zero high half;
- division on both sides of `GMP_DIV_DIGITS`, all sign combinations, exact quotients, and remainders of 1 and `y - 1`;
- `to_s`, `to_i` and `Integer()` in bases 10, 7 and 36 over the same range;
- `pow(e, m)` with known answers, including a zero going in and a zero coming out.

`test_bignum.rb`, `test_integer.rb` and `test_integer_comb.rb`: 170 tests, 0 failures, on the patched build and on master. I broke the patch in five ways to check the tests. Each broken build fails the new tests with a message that names the operand lengths. The existing tests caught each one only as a crash, a hang or an `Integer#digits` mismatch.

### Who is affected

`configure` links GMP when it finds it. The official Docker images, the Debian and Ubuntu packages, and ruby-build on a Mac with Homebrew's gmp all link it. Homebrew's own `ruby` is built `--without-gmp`. Only numbers past 20 BDIGITs (about 190 decimal digits) take this path.
