# YJIT and ZJIT on Ruby master: levers, stats, and missed optimizations

Lane: runtime levers in YJIT and ZJIT on Ruby master (`opt/ruby-master`, 3732ab9a9f), and what
their stats say about the five web workloads Python leads (Router, TextProcessing,
ReportAggregate, SessionSign, RequestParse) and the Benchmarks Game tests Python wins.
Written December 22, 2026. No timing claims here: other agents shared the machine, so every
number below is a count from `--zjit-stats`/`--yjit-stats`, a relative share from a short
macOS `sample` profile, or a figure quoted from `results/`. The measurement agent should time
the candidates at the end.

Everything this lane made is under `research/jit/`:

- `stats.rb`: runs one web workload, resets JIT stats after warm-up, prints steady-state stats.
  `ruby --zjit-stats-quiet research/jit/stats.rb NAME [warmup] [measured] [inner]`
  (or `--yjit-stats=quiet`). It prints the checksum to stdout.
- `loop.rb`: runs a workload for N seconds, for `sample`. `knuc_stats.rb`, `knuc_loop.rb`: the
  k-nucleotide hot function without fork.
- `selfshare.sh`, `sampletree.py`: self and inclusive shares from macOS `sample` output.
- `out/`: every stats dump (`zjit-*.txt`, `yjit-*.txt`, `zjit-prelude-*.txt`) and profile
  (`sample-*.txt`), plus `hir-router.txt` (optimized HIR of the Router loop).
- `jit_prelude.rb`: prototype of an upstream change (Ruby definitions of C iterators).
- `repro/`: two reduced scripts for the missed optimizations below.
- `patches/`: two prototype CRuby patches; `build/ruby-zjitfix/` is master 3732ab9a9f with both
  applied, run through `build/zjitfix-ruby` (no install; it runs from the build tree).
  `build/prefix-nogmp/` is master 3732ab9a9f configured `--without-gmp` (see pidigits).

## Short answer

**No JIT flag makes Ruby win the five workloads Python leads, because almost none of their
time is in JIT code.** In the ZJIT profiles, samples in generated code (and every function too
small to list) are 7 to 21% of the main thread; the rest is C: Onigmo, string building, OpenSSL,
the JSON extension, the GC, and C iterators calling blocks. The interpreter-vs-JIT gap in
`results/web.json` agrees: TextProcessing 214.5 ms interpreted vs 205.5 YJIT (4%), SessionSign
275.0 vs 253.5 (8%). Steady-state stats show no side exits worth the name, no failed
compilations and no invalidations in any of the five (details per workload below).

What does move them is in C, plus three JIT-side missed optimizations that show up in the
stats and that we could fix or work around:

1. **ZJIT ignores a statically known receiver type when the profile is "skewed megamorphic".**
   One-line patch in `patches/zjit-skewed-megamorphic-static-type.patch`, verified.
2. **Neither JIT specializes `each { |k, v| }` over an array of pairs** (one Array yielded to a
   two-parameter block). Every call falls back to the generic `invokeblock` path. Repro in
   `repro/autosplat_block.rb`. RequestParse does this twice per form field.
3. **Blocks called from C iterators** (`each_with_index`, `count`, `sum`, `group_by`, `sort_by`,
   `Range#each`) cost a C-to-JIT transition per element, and `break` out of them unwinds with
   setjmp/longjmp. CRuby already defines `Array#each`, `#map`, `#select`, `#find` in Ruby for the
   JITs (`array.rb`, `with_jit`); extending that list removes both costs. Prototype in
   `jit_prelude.rb`.

And two C findings this lane ran into that are bigger than anything in the JITs:

4. **`sort_by` with an array key spends most of its time in `Array#<=>`'s recursion guard.**
   That is 17% of ReportAggregate. Prototype patch `patches/array-cmp-flat-fastpath.patch`.
5. **The pidigits "regression" on master is GMP, not master.** Our master links GMP; Homebrew's
   4.0.5 doesn't. With GMP, Ruby converts both operands to GMP and back on every division of a
   number over 640 bits, and the conversion is 56% of pidigits' time against 1.6% for GMP's
   actual division.

## Ruby 4.1.0 release status

Ruby 4.1.0 isn't out as of December 22, 2026. The latest release post is
[Ruby 4.1.0-preview2, December 8, 2026](https://www.ruby-lang.org/en/news/). Ruby 3.3.0, 3.4.0 and
4.0.0 all shipped on December 25, so the 25th is the expected date, by precedent only. Note
also that the current 4.0 patch release is 4.0.10 (November 18, with seven Regexp and String
case-conversion security fixes); the `ruby-4.0.5-yjit` reference config is five patch
releases behind.

NEWS for 4.1.0 (in `src/ruby-fresh/NEWS.md`, also [online](https://docs.ruby-lang.org/en/master/NEWS_md.html))
says ZJIT "is now faster than YJIT on many benchmarks" but may still be slower "on larger
benchmarks or applications as of Ruby 4.1.0 preview releases". The ZJIT work that landed in 2026:
method inlining, including methods that yield ([GH-16966](https://github.com/ruby/ruby/pull/16966));
lightweight frames, where JIT-to-JIT calls write no full control frame
([GH-16262](https://github.com/ruby/ruby/pull/16262)); a linear-scan register allocator,
load-store optimization and redundant guard elimination; inlined GC allocation fast paths;
compiled blocks, `super`, splats, kwargs and `...`; and stats as JSON with `--zjit-stats=FILE.json`.
YJIT gained Windows support and `RubyVM::YJIT.max_compile_time_ns=`. Takashi Kokubun's RubyKaigi
2026 talk ["Lightning-Fast Method Calls with Ruby 4.1 ZJIT"](https://rubykaigi.org/2026/presentations/k0kubun.html)
argues for moving from YJIT to ZJIT in 4.1; Max Bernstein's
["The inliner is yielding benefits for ZJIT"](https://bernsteinbear.com/blog/zjit-inliner-invokeblock/)
(July 2026) describes inlining `Array#each` so `invokeblock` becomes a direct block call, and says
it needed a larger `--zjit-inline-threshold` because of `each`'s size. The
[speed.ruby-lang.org](https://speed.ruby-lang.org/) dashboard (successor of speed.yjit.org) shows
YJIT 4.1.0dev about 99% faster than the interpreter on the ruby-bench geomean (latest run listed
September 20, 2026) and no ZJIT column on its front page; its per-run pages from July 2026
([example](https://speed.ruby-lang.org/benchmarks/bench-2026-07-16-005229.html)) carry ZJIT
numbers. We found no published December 2026 head-to-head of ZJIT and YJIT on railsbench.

## Every runtime lever on master

From `ruby --help` and the option parsers (`zjit/src/options.rs`, `yjit/src/options.rs`):

**ZJIT, documented:** `--zjit`, `--zjit-mem-size` (default 128 MiB), `--zjit-call-threshold`
(default 30), `--zjit-num-profiles` (default 5; profiling runs on calls 25 to 30),
`--zjit-stats[=file|.json]`, `--zjit-stats-quiet`, `--zjit-disable`, `--zjit-perf[=iseq|hir]`,
`--zjit-log-compiled-iseqs`, `--zjit-trace-exits[=counter]`, `--zjit-trace-exits-sample-rate`,
`--zjit-trace-compiles`, `--zjit-trace-invalidation`.

**ZJIT, undocumented but parsed:** `--zjit-exec-mem-size` (64 MiB), `--zjit-inline-threshold`
(30 YARV words per callee; 0 turns inlining off), `--zjit-inline-budget` (200 HIR instructions
per caller; 0 is unlimited), `--zjit-inline-max-iterations` (10), `--zjit-inline-deny=Class#m,...`,
`--zjit-max-versions` (4), `--zjit-num-exits-until-invalidate`, `--zjit-allowed-iseqs=FILE`,
`--zjit-disable-hir-opt`, `--zjit-no-exit-counting`, `--zjit-trace-fallbacks`, and the dump
options (`--zjit-dump-hir[=all|debug|DIR]`, `-hir-init`, `-hir-graphviz`, `-lir`, `-disasm`).

**YJIT:** `--yjit`, `--yjit-mem-size` (128 MiB), `--yjit-exec-mem-size`, `--yjit-call-threshold`,
`--yjit-cold-threshold` (200K), `--yjit-stats[=quiet]`, `--yjit-log`, `--yjit-disable`,
`--yjit-code-gc`, `--yjit-perf`, `--yjit-trace-exits[-sample-rate]`; undocumented
`--yjit-max-versions` (4), `--yjit-temp-regs`, `--yjit-no-type-prop`, and `--yjit-c-builtin`,
which turns off the Ruby definitions of `Array#each` and friends (the opposite of what we want).

**Environment:** `RUBY_YJIT_ENABLE=1` and `RUBY_ZJIT_ENABLE=1` (`ruby.c`) are the same as the
flags. GC variables (`RUBY_GC_HEAP_INIT_BYTES`, `RUBY_GC_MALLOC_LIMIT`, growth factors) are
another lane's; the README already found they change nothing for TextProcessing.

**What the levers do to these workloads (counts, steady state):**

| Setting | Effect in the stats |
|---|---|
| `--zjit-call-threshold`, `--yjit-call-threshold` | Warm-up only; the harness scores the second half. At 200, ZJIT's ReportAggregate inlined 168,000 block sends that default compiles as calls, but Router gained 30,000 dynamic sends and lost its 3 inlined methods. Mixed. |
| `--zjit-num-profiles=20` | Slightly more dynamic sends in TextProcessing and SessionSign. No gain. |
| `--zjit-inline-threshold=200` | More inlining everywhere it applies: ReportAggregate 9 methods inlined (0 at default), OrmHydrate 29,000 inlined block sends, SessionSign 3,500, RequestParse 2,100. No new exits. Candidate. |
| `--zjit-inline-threshold=200 --zjit-inline-budget=0` | ReportAggregate 574,560 inlined block sends, OrmHydrate 45,000; but RequestParse gets worse: 130,968 dynamic sends (91,068 at default) and 5,407 side exits (0 at default). Candidate for timing, risky on RequestParse. |
| `--yjit-mem-size`, `--zjit-mem-size`, exec-mem | Irrelevant: code regions are 0.2 to 0.6 MB. |

There is no hidden switch that turns a C-bound workload into a JIT-bound one.

## The five workloads, under the stats

Stats are per 9 to 120 `run` calls after warm-up; files in `research/jit/out/`. Profile shares
are of the main thread in a 3 to 4 second `sample` of ZJIT (`out/sample-zjit-*.txt`).

**Router** (Ruby ~252 YJIT / 261 ZJIT vs Python ~211). ZJIT compiles everything: no dynamic
sends, 3,037,441 sends all optimized. 92% of not-inlined C calls are `Regexp#match`
(705,840, 23.5 per path). The one side exit is `exception_handler`, 27,960 times, once per path:
that is the `break` out of `each_with_index`. YJIT shows the same: `num_throw_break` 27,960 and
697,131 `interp_return` exits (a block returning to the C iterator each attempt). Profile:
`rb_reg_match_m` 51% inclusive, of which Onigmo matching 35%, `reg_prepare_re` 5.7%,
`rb_backref_set`/svar 4 to 5%; the `each_with_index` machinery around it
(`rb_vm_yield_with_cfunc`, `each_with_index_i`, `rb_yield_values`) is a C-to-JIT transition per
regex attempt; the `break` costs `rb_ec_tag_jump` 3.0%, `rb_zjit_materialize_frames_for_longjmp`
2.8%, `vm_exec_handle_exception` 2.4%, `rb_zjit_throw` 1.4%.

**TextProcessing** (Ruby ~206 vs Python ~134). Nothing to fix in the JIT: no dynamic sends, no
exits, no throws. The C calls are `String#gsub` (53%), `start_with?`, `[]`, `split`. Profile:
`str_gsub` 70% inclusive, of which `rb_reg_search_set_match` 49% and Onigmo
(`onig_search_gpos`) 31%; `rb_str_split_m` 20.6%; `coderange_scan` 5.0%, almost all from
`rb_enc_cr_str_buf_cat` inside gsub (4.3%): gsub appends pieces of a string whose code range is
already known (7-bit) with the code range marked unknown, so each piece is rescanned. That is a
CRuby C fix (pass the source's code range for its substrings), not a JIT one. GC sweeping and
allocation are about 8 to 10%.

**ReportAggregate** (Ruby ~227 ZJIT vs Python ~165). ZJIT: 2,400 dynamic sends of 6,155,131,
all `invokeblock_polymorphic_miss` at `top.each { |id, total| }` (the auto-splat case, item 2).
YJIT: the same 2,400 as `iseq_arity_error`, plus 1,027,581 `interp_return` exits with an average
of 22 instructions in YJIT between them: blocks called from C (`group_by`, `count`, `sum`,
`sort_by`, `transform_values`). Profile: `enum_sort_by` 26.7% inclusive, nearly all of it
`sort_by_cmp` → `rb_ary_cmp` → `exec_recursive` (17.0%), because `sort_by { [-total, id] }`
compares two-element arrays and `Array#<=>` always takes the recursion guard (a hash lookup in
thread-local state) and calls `Integer#<=>` through `rb_funcallv`. Python compares tuples in C
with no guard. Hash lookups with symbol keys (`rb_hash_aref`) are 22%; `rb_yield` from C
iterators 39%.

**SessionSign** (Ruby ~254 vs Python ~211). Not a JIT workload: 9,000 dynamic sends
(`JSON.generate` with complex argument passing) of 432,100; no exits. Profile:
`ossl_hmac_initialize` 48.8% (key and context setup inside OpenSSL 3: `EVP_DigestSignInit`,
`new_raw_key_int`, method fetches), `ossl_hmac_hexdigest` 15.1%, JSON parse 13.2%, GC 13%. The
levers here are in OpenSSL usage (reuse one `OpenSSL::HMAC` and `reset` it, or a Digest-based
HMAC, both covered in the README's SessionSign section), which is another lane.

**RequestParse** (Ruby ~188 vs Python ~181). ZJIT: 91,068 dynamic sends of 1,668,841, all
`invokeblock_polymorphic_miss`, and they are exactly the two `|k, v|` blocks:
`ary.each do |k, v|` inside `URI.decode_www_form` (stdlib, `uri/common.rb:650`) and the
workload's `(params + form).each { |k, v| }`, 43,884 each. YJIT reports the same 87,768 calls as
`iseq_arity_error`, plus 10,800 `iseq_missing_optional_kw` (the `decode_www_form` call with its
keyword defaults). Profile: `rb_str_enumerate_lines` (the `each_line` in `decode_www_form`) 50%
inclusive, gsub 29%, split 22%, allocation and GC about 20%.

## Benchmarks Game losers

The JITs don't matter on these four: in `results/benchmarksgame.json` the interpreter and both
JITs are within 2% on reverse-complement (3.50, 3.56, 3.54 s), regex-redux (4.13, 4.11, 4.23 s) and
pidigits (10.91, 11.12, 11.06 s), and k-nucleotide gains 18% (21.6 to 17.7 s) against Python's 8.5.

- **k-nucleotide**: the hot loop (`knuc_stats.rb`, ZJIT) has no dynamic sends and no exits.
  Per position it calls `String#[]` (allocates a substring), `rb_hash_aref`, `rb_hash_aset`
  (string key: hash, and dup-and-freeze on insert), and `rb_vm_env_write`, a C call to store the
  `for` loop variable into the method's environment, 2M times. The block is called from C
  (`Range#each`): YJIT shows 1,999,962 `interp_return` exits, average 21 instructions per entry.
  Two JIT-side items: ZJIT could store to a parent environment inline instead of calling
  `rb_vm_env_write`, and `Range#each` over Integers could join the `with_jit` Ruby definitions,
  like `Integer#times` in `numeric.rb`.
- **reverse-complement, regex-redux**: C-bound (`delete!`, `reverse!`, `tr!`, `scan`, `gsub!`);
  Python's regex-redux calls PCRE2 with its JIT through ctypes. Nothing for YJIT or ZJIT.
- **pidigits: GMP conversion, found.** Master 10.9 to 11.1 s vs 4.0.5's 6.3 s. `opt/ruby-master`
  and `opt/ruby-master-fresh` define `Integer::GMP_VERSION` ("GMP 6.3.0"; the configure line
  passes Homebrew's gmp in `--with-opt-dir`), Homebrew's 4.0.5 doesn't. Profile on master
  (`out/sample-yjit-pidigits.txt`): `bary_divmod_gmp` 58.5% inclusive, of which `__gmpz_import`
  34.3% and `__gmpz_export` 21.9%, and GMP's division itself (`__gmpz_tdiv_qr`) 1.6%.
  `bignum.c` sends every division with a dividend over `GMP_DIV_DIGITS` (20 32-bit digits, 640
  bits) to GMP, converting both operands with `mpz_import(..., sizeof(BDIGIT) = 4, ...)` and back
  with `mpz_export`. With 4-byte words GMP can't take its memcpy path (that needs words the size
  of its 8-byte limb), so each conversion is a generic byte loop. pidigits divides ~30,000-bit
  numbers by numbers of the same size for a one-digit quotient, where Ruby's own schoolbook
  division is linear and the conversions are pure overhead. Fixes: build with `--without-gmp`
  (as Homebrew does; candidate below), or upstream: import and export with 8-byte words on
  64-bit little-endian, and use GMP division only when the quotient is long.
  The `--without-gmp` build (`research/jit/build/prefix-nogmp`, verified: no `GMP_VERSION`,
  pidigits output hashes the same as master's) profiles as `bary_mul` 47% and division 32%
  (`out/sample-yjit-pidigits-nogmp.txt`). If multiplication costs the same in both builds, the
  run takes about 0.56 of master's samples, which would put it near 4.0.5's 6.3 s. That is a
  profile-derived estimate for the measurement agent to check. Python's pidigits
  program calls GMP directly through ctypes, which the Benchmarks Game marks with "*".

## Missed optimizations, with evidence

### 1. ZJIT: a known receiver type loses to a "skewed megamorphic" profile

`Function::resolve_receiver_type` (`zjit/src/hir.rs:4885`) falls back to the statically known
class when the profile is `NoProfile`, `Polymorphic` or `Megamorphic`, but not when it is
`SkewedMegamorphic` (more than 8 profiled types, one of them 75% or more). Profiled types include
shape and flags, so arrays of different slot sizes count as different types. The
`type_specialize` pass then emits a dynamic `Send` with reason `SendMegamorphic` even when the
receiver has just been guarded `ArrayExact`.

Seen in Router with `jit_prelude.rb` and `--zjit-inline-threshold=200`: ZJIT inlines the Ruby
`each_with_index` and the block into the loop, but the inlined `length` and `self[i]` stay
dynamic (`out/hir-40761`, lines 4760 and 4773: `Send v102, :length # SendFallbackReason: Send:
megamorphic call site` where `v102:ArrayExact`). Stats: 1,412,270 `send_megamorphic`
fallbacks, two per regex attempt. With `--zjit-allowed-iseqs` limited to the workload (so the
callee carries no polluted profile) the same code has zero dynamic sends (`out/hir-router.txt`).

Fix: add `| ReceiverTypeResolution::SkewedMegamorphic { .. }` to that match arm
(`patches/zjit-skewed-megamorphic-static-type.patch`). On the patched build, the same Router run
has 725 dynamic sends instead of 1,412,995, 29 throws instead of 27,960, and the checksum
matches; all eight web checksums match on the patched build. It is present unchanged in
`src/ruby-fresh` (8b26712bad). This affects any inlined method whose own profile was collected
from many callers, so it should matter beyond this benchmark; worth filing upstream.

A related, smaller gap: `single_class_ignoring_slot_size` folds slot-size variants of one class
only for polymorphic profiles, not megamorphic ones, so an Array method called on arrays of many
sizes, with no static type, can go megamorphic for no reason.

### 2. Both JITs: `pairs.each { |k, v| }` isn't specialized

`repro/autosplat_block.rb`: the same loop written `{ |k, v| }` vs `{ |kv| kv[0] ... kv[1] }`.

```
ZJIT  splat_form: dynamic_send_count=100000 {send_fallback_invokeblock_not_specialized: 100000}
ZJIT  index_form: dynamic_send_count=0
YJIT  splat_form: send_iseq_arity_error=100000
YJIT  index_form: send_iseq_arity_error=0
```

ZJIT's `can_direct_invoke_block_iseq` (`hir.rs:3390`) requires `argc == lead_num`, so a yield of
one Array to a two-parameter block (the auto-splat in `arg_setup_block`) always takes the generic
`rb_vm_invokeblock`. YJIT bails out the same way. When the call site is polymorphic the ZJIT
counter reads `invokeblock_polymorphic_miss` instead, which hides the reason (RequestParse,
ReportAggregate). This is everyday Ruby: `hash.to_a.each { |k, v| }`, `each_slice(2) { |a, b| }`,
`zip(...).each { |a, b| }`, and `URI.decode_www_form` itself. Python specializes the equivalent
`for k, v in pairs` (`UNPACK_SEQUENCE_TWO_TUPLE`). Fix: when the profiled argument is an Array
and the block is simple with `lead_num > 1`, guard on Array and load its elements, padding with
nil. In this benchmark it touches RequestParse (87,768 calls per 9 runs, about 9,750 per run) and
ReportAggregate (20 per run). Not prototyped.

### 3. Blocks called from C iterators, and `break` through them

Router's `@routes.each_with_index do |(_, re), i| ... break` goes `Array#each` (Ruby) → ifunc
`each_with_index_i` (C) → `rb_yield_values` → JIT block, per attempt, and `break` throws through
the C frame with setjmp/longjmp, materializing ZJIT's lightweight frames first. ReportAggregate's
`count`, `sum`, `group_by`, `sort_by` and k-nucleotide's `Range#each` are C-to-block calls too.

`jit_prelude.rb` defines `Array#each_with_index`, `#count`, `#sum` and `#group_by` in Ruby (block
forms only; other forms go to the C originals), as `array.rb` already does for `each`, `map`,
`select` and `find` under `with_jit`. Stats with the prelude:

- Router, ZJIT defaults: the `each_with_index` frame is gone from the C calls, but the block has
  `break`, and ZJIT only direct-calls a block that may throw when the yielding method is inlined
  (`can_direct_invoke_block_iseq(..., allow_throw)`), so it becomes 705,840
  `invokeblock_not_specialized` and still throws 27,960 times.
- Router, `--zjit-inline-threshold=200`: `each_with_index` and the block are inlined into the
  loop (705,144 inlined block sends) and `break` becomes a jump: 29 throws instead of 27,960. On
  stock master the inlined `length`/`[]` then hit item 1 (1.41M megamorphic sends); on the
  patched build they don't.
- ReportAggregate: `count`, `sum`, `group_by` compile, and their C entries disappear from the
  not-inlined list (600 C calls per 120 runs, from 3,720).

The reduced script `repro/inline_megamorphic.rb` shows the clean case (no profile pollution):
`--zjit-inline-threshold=200` takes throws from 40,000 to 29 and dynamic sends from 620,000 to 29.

All eight checksums match with the prelude. As a configuration this is borderline (see fairness):
it changes the runtime, not the workload, and it is what CRuby would ship if upstream extended
the `with_jit` list. The fair report is "master plus a proposed upstream change".

### 4. C: `Array#<=>` always takes the recursion guard

`rb_ary_cmp` (`array.c:5780`) calls `rb_exec_recursive_paired` for every comparison, and
`recursive_cmp` calls `<=>` on each element pair through `rb_funcallv`, with no Fixnum or String
fast path. `patches/array-cmp-flat-fastpath.patch` compares Fixnum/Fixnum and plain
String/String pairs directly (when `Integer#<=>`/`String#<=>` aren't redefined) and falls back to
the guarded path at the first other pair. On the patched build `test/ruby/test_array.rb` passes
(515 tests, 24,905 assertions), results on a set of edge cases (mixed types returning nil,
bignums, floats, unequal lengths, a recursive array) match master, and every checksum matches.
Profile share of `enum_sort_by` in ReportAggregate went from 26.7% to 11.4% (`sort_by_cmp` 21.7%
to 5.2%); if the rest of the work is unchanged, that is roughly 17% fewer samples per run, an
estimate the measurement agent should check by timing.

### 5. Smaller items seen in passing

- gsub rescans code ranges of pieces of a 7-bit string (`coderange_scan` 4.3% of
  TextProcessing), C fix in `str_gsub`.
- ZJIT stores to a parent-scope local through a C call (`rb_vm_env_write`): 2M calls in
  k-nucleotide, 55,920 per 30 runs in Router.
- `Hash#[]` with Symbol keys stays a C call (`rb_hash_aref` is 59% of ZJIT's C calls in
  ReportAggregate); string equality `rb_yarv_str_eql_internal` is a C call too (720,000), even
  when both sides are the same interned literal.

## Candidates

Ordered from plainly fair to borderline. Interpreter paths are relative to the project root.

1. **`zjit-inline-200`**: `opt/ruby-master/bin/ruby --zjit --zjit-inline-threshold=200`. Stock
   master, one documented-in-source tuning knob. More inlining in ReportAggregate, OrmHydrate,
   SessionSign, RequestParse; no new exits. Expect small changes; time it on all eight web
   workloads, since a knob is fair only if it is kept for every workload.
2. **`zjit-inline-200-unbounded`**: add `--zjit-inline-budget=0`. Most inlining in
   ReportAggregate (574,560 block sends inlined) and OrmHydrate, but more dynamic sends and 5,407
   side exits in RequestParse. Time it; keep only if it wins overall.
3. **`ruby-nogmp`**: master 3732ab9a9f built `--without-gmp`, `research/jit/build/prefix-nogmp/bin/ruby`
   (same configure line as `opt/ruby-master` minus gmp). Targets Benchmarks Game pidigits.
   Fair: a build option, the one Homebrew's bottle uses, and Python's own `int` doesn't use GMP
   either. It should change nothing else; bignum-heavy code with huge quotients would lose GMP's
   faster division, which no workload here does.
4. **`zjit-prelude-inline`**: `research/jit/build/zjitfix-ruby --zjit --zjit-inline-threshold=200
   -r ./research/jit/jit_prelude.rb` (the `-r` path must resolve from the harness's working
   directory, so pass an absolute path in CONFIGS). Patched runtime: Ruby iterators, the ZJIT
   type fix and the `Array#<=>` fast path. Targets Router and ReportAggregate. It can't apply to the
   Benchmarks Game, whose command lines are fixed. Report as "master + proposed upstream patches",
   never as Ruby 4.1.
5. **`zjitfix`**: `research/jit/build/zjitfix-ruby --zjit` (or `--yjit`): the two C/Rust patches
   without the prelude. Isolates the `Array#<=>` effect on ReportAggregate (the ZJIT patch does
   nothing without inlined methods whose profiles are polluted).

## Fairness notes

- A JIT flag is fair only if the same flag runs every workload. Picking YJIT for Router and ZJIT
  for ReportAggregate is per-workload tuning; Python has no comparable choice except JIT on or
  off. Report one Ruby config per row, or show both JITs as separate configs, as now.
- Candidates 4 and 5 are patched runtimes. They show what upstream changes would buy; they are
  not Ruby 4.1. The fair Python counterpart would be CPython with equivalent patches, which
  nobody wrote, so label them as projections. `jit_prelude.rb` monkeypatches core classes; that
  is not idiomatic application code and must never be described as such.
- `ruby-nogmp` is a plain build option and needs no label beyond the configure line.
- No change here touches the Python side.
