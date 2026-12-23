# Draft: bug report (not posted)

Feature #12497 ("GMP version of divmod may be slower", 2016, assigned to akr) reports the same
symptom on the same benchmark. Check its latest notes first. If it is still open, post the
Description below as a note there, with the patch attached, rather than opening a new ticket.
The fields below are for a new ticket if that is preferred.

**Tracker:** Bug

**Subject:** Bignum division and multiplication with GMP spend most of their time in mpz_import/mpz_export

**ruby -v:** ruby 4.1.0dev (2026-12-21T19:49:49Z master 8b26712bad) +PRISM [arm64-darwin25]

**Description:**

On a Ruby built with GMP, the Benchmarks Game pidigits program runs about twice as slow as on a
Ruby built without GMP. This looks like the cause of #12497.

I profiled it. Most of the time goes to converting numbers to and from GMP, not to GMP's
arithmetic. On pidigits 8000, `__gmpz_import` and `__gmpz_export` take 58% of the samples.
GMP's own `mpn` functions take about 2%.

The reason is in how we call `mpz_import`. `bdigits_to_mpz` passes `sizeof(BDIGIT)` as the word
size. BDIGIT is 4 bytes and a GMP limb is 8 bytes on 64-bit platforms. `mpz_import` only has a
fast path when the word size equals the limb size. Otherwise it shifts the number in one byte at
a time. `mpz_export` does the same on the way out.

pidigits makes this visible because it divides two numbers of nearly the same length and gets a
one-digit quotient. The division is one pass, but `bary_divmod_gmp` first imports both operands
and then exports the quotient and the remainder.

Instructions retired for pidigits 5000 (macOS, `/usr/bin/time -l`):

| Build | Instructions |
|---|---:|
| master with GMP | 27.8 G |
| Ruby 4.0.10 and 3.4.13 with GMP | 27.8 G |
| master, GMP division path disabled | 12.2 G |
| master with GMP and the attached patch | 8.4 G |

Instructions per `x / y` (sizes in decimal digits):

| x / y | master | GMP division disabled | patched |
|---|---:|---:|---:|
| 5,000 / 4,999 | 90,189 | 26,905 | 14,298 |
| 100,000 / 99,999 | 1,669,216 | 459,365 | 162,175 |
| 5,200 / 5,000 | 111,114 | 216,907 | 32,999 |
| 100,000 / 50,000 | 11,279,987 | 471,333,360 | 10,350,202 |

The attached patch keeps the GMP threshold as it is. When a BDIGIT is half a limb, it packs two
BDIGITs into each limb with `mpz_limbs_write` and unpacks them with `mpz_limbs_read`. It uses
shifts, so byte order does not matter. Other layouts keep `mpz_import` and `mpz_export`. The
`mpz_limbs_*` functions need GMP 6.0 or later.

With the patch, GMP division is faster than our own division at every size I tried above about
100 BDIGITs, even for a one-digit quotient. No case I measured got slower than master. Large
multiplications also get cheaper, because `bary_mul_gmp` uses the same helpers: 1,000 by 1,000
digits goes from 39,828 to 18,963 instructions.

I also tried the simpler fix of sending short quotients to `bary_divmod_normal`. It fixes
pidigits, but our schoolbook division is already slower than master's GMP route once the
quotient is longer than about 10 BDIGITs, so it makes some divisions up to 2x slower. That is why
I went with the conversion.

One case stays slower than without GMP: a quotient of one or two BDIGITs on a number under about
90 BDIGITs. There the fixed cost of a GMP call (four `mpz_t`s) dominates. The patch still makes
it 1.7x to 3x cheaper than today. Tuning `GMP_DIV_DIGITS` for that case could be a separate
change.

To reproduce:

```ruby
x = 7**5917 % 10**5000 + 10**4999   # 5000 digits
y = x / 3 + 12345                   # same length, quotient 2 or 3
t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
100_000.times { x / y }
p Process.clock_gettime(Process::CLOCK_MONOTONIC) - t
```

On my machine (busy, median of three runs) this takes 0.78 s on master with GMP, 0.12 s with the
patch, and 0.19 s on Ruby 4.0.5 built without GMP.

test/ruby/test_bignum.rb, test_integer.rb and test_integer_comb.rb pass with the patch.

Homebrew builds Ruby `--without-gmp`, so most macOS users don't see this. The official Docker
images, the Debian and Ubuntu packages, and ruby-build on a Mac with Homebrew's gmp installed
all link GMP.
