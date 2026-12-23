Target: Shopify/ruby issues (where the YJIT and ZJIT team track work). Not posted.
Could also go as a comment on Shopify/ruby#1030 next to commit c19.

---

Title: YJIT/ZJIT: a hot `while` loop in a method called fewer than 30 times never compiles

I ran Are We Fast Yet on Ruby master (8b26712bad) and CPython main on an M2 Pro. Mandelbrot is
the one benchmark where Ruby loses to CPython. The reason is warm-up, not code quality.

AWFY's Mandelbrot does all its work in one call to `mandelbrot(size)` per iteration: three
nested `while` loops. AWFY's own rebench.conf runs Ruby for 5 iterations. I ran 12. Both JITs
count method entries only, so `mandelbrot` compiles on its 30th call and never compiles in
either setup. `--yjit-log` and `--zjit-log-compiled-iseqs` stay empty.

Once it compiles, both JITs are fast:

| | Iterations 1-12 | Iterations 31-40 |
|---|---|---|
| Interpreter | 172 ms | 172 ms |
| `--yjit` | 173 ms | 80 ms |
| `--zjit` | 173 ms | 78 ms |
| `--yjit --yjit-call-threshold=1` | 81 ms | 80 ms |
| CPython 3.16a, JIT off | 95 ms | 95 ms |

(`harness.rb Mandelbrot 40 220`, medians of 5 runs.) So Ruby would win this benchmark by about
17% after 30 calls, and loses by 1.8x before that.

A second case: the Benchmarks Game k-nucleotide algorithm, ported from the Python program. Its
counting method runs once per worker, with a `while` over the whole sequence. Neither JIT
compiles it. With `--yjit-call-threshold=1` it takes 12% fewer cycles. With
`--zjit-call-threshold=1` it compiles with no profile, side-exits early and stays in the
interpreter for the rest of the call, so nothing changes.

I know blocks are not affected: `each` and `times` call a block, and the block compiles after
30 iterations. This is only about explicit loops in methods that are called a few times.
Servers almost never hit it. Scripts, one-shot jobs and numeric code do.

I saw that 98b8881e73 on `zjit-headline20` (#1030, c19) counts sampled backward branches
toward the call threshold. That would fix Mandelbrot from the second call on. Is it planned
for master? And is entering compiled code at a loop header (OSR) on the roadmap for ZJIT? That
is the only thing that would help a method called once. I can share the scripts and stats.
