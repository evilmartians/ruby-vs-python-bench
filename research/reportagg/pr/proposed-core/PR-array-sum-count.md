# Define Array#count and #sum in Ruby for the JITs

Draft, not filed. Branch `proposed-core` in `src/ruby-proposed` (on master 8b26712bad), commit 2 of 3.
Patch: `0002-Define-Array-count-and-sum-in-Ruby-for-the-JITs.patch` in this folder.
Microbenchmark: `benchmark/array_sum_count.yml` (in the patch); instruction counts below come from
`research/reportagg/bench/array_sum_count_insns.rb` with `research/reportagg/core/insns_micro.sh`.

This is "PR A" from the review of `pr/ruby-iterators`: only `count` and `sum`, which Array already
defines in C, so the method owner doesn't change. `each_with_index` and `group_by` are left out
(under a JIT they became Array-owned, so `Enumerable` patches made after boot stopped reaching
arrays, and `TestBacktrace#test_caller_limit_cfunc_iseq_no_pc` failed).

## Title

Define Array#count and #sum in Ruby for the JITs

## Body

`array.rb` already swaps `Array#each`, `#map`, `#select` and `#find` for Ruby definitions under
`with_jit`, so YJIT and ZJIT can call or inline the block instead of going C, then VM, then JIT for
every element. This does the same for `count` and `sum`, two block-taking methods that show up a
lot in reporting code (`orders.count(&:paid?)`, `items.sum { _1.price * _1.qty }`).

Array defines both in C already, so `Array.instance_method(:sum).owner` is Array with or without
a JIT, and nothing that patches `Enumerable` changes behavior.

Each definition follows the existing pattern (`rb_builtin_basic_definition_p` guard, `undef`,
`Primitive.attr! :inline_block, :always_inline, :c_trace, :without_interrupts`, the
`rb_builtin_ary_*` primitives) and runs only the block form itself:

- `count { }` loops in Ruby. `count` without a block returns the length, and `count(obj)` calls the
  same C loop as before (`ary_count_equal`, split out of `rb_ary_count`).
- `sum { }` with a Fixnum `init` (the default 0) adds Fixnum block values through a primitive that
  does what `rb_ary_sum` does, with no call to `Integer#+`. At the first value that isn't a Fixnum,
  or a total that would leave Fixnum range, it hands over to `rb_ary_sum`'s own loop, split out as
  `ary_sum_from` so it can resume at that element with the running total. So Floats still get
  Kahan-Babuska summation (`([0.1] * 10).sum { _1 } == 1.0`), and Rationals, Bignums, Complex and
  `init`'s `#+` behave exactly as before. Blockless `sum` and any non-Fixnum `init` call
  `rb_ary_sum` directly. `ary_sum_from` is `ALWAYS_INLINE`, so `rb_ary_sum` keeps a copy compiled
  like the loop it had before the split.
- `count(obj) { }` warns "given block not used" at the caller's line, as the C method does. The
  location comes from `rb_ec_caller_source_location` (new, in `vm_backtrace.c`), which reads the
  first non-`<internal:` frame from the backtrace without calling
  `Thread::Backtrace::Location#path` or `#lineno`, so a redefined `Location#path` can't run.

One visible difference, the same as for `Array#each` on master: with a JIT on, `TracePoint`
reports `:call` for these two methods where the C ones report `:c_call`.

Two ZJIT HIR snapshot tests (`test_inline_block_return_keeps_static_types_of_inlined_method`,
`test_send_with_proc_block_arg_to_rest_optional_keyword_callee`) call a blockless `Array#sum`.
It's now an inlined Ruby frame (`PushInlineFrame :sum` and an `InvokeBuiltin`) instead of a
`CCallVariadic`, so their snapshots are updated. What each test checks is unchanged.

### Numbers

Instructions retired per call (deterministic estimates from `/usr/bin/time -l`, not times), master
8b26712bad against this branch, both `-O3`. Each loop is a method, so both JITs compile it:

| | YJIT master | YJIT patch | ZJIT master | ZJIT patch |
|---|---:|---:|---:|---:|
| `big.sum { _1 }` (1,000 Integers) | 400,225 | 180,632 | 411,828 | 163,839 |
| `big.count { _1 > 1 }` | 405,823 | 157,526 | 416,593 | 124,603 |
| `[1, 2, 3].sum { _1 }` | 1,423 | 719 | 1,469 | 642 |
| `[1, 2, 3].count { _1 > 1 }` | 1,381 | 597 | 1,422 | 462 |
| `big.sum` (blockless) | 14,197 | 14,337 | 14,289 | 14,476 |
| `[1, 2, 3].sum` (blockless) | 254 | 306 | 266 | 287 |
| `[1, 2, 3].sum(0)` | 262 | 328 | 274 | 313 |
| `[1.0, 2.5, 0.25].sum` | 373 | 425 | 384 | 406 |
| `[1, 2, 3].count` | 158 | 131 | 164 | 113 |
| `[1, 2, 3].count(2)` | 271 | 303 | 280 | 303 |

The block forms take 50 to 70% fewer instructions. The blockless forms that still go to C pay for
the Ruby frame: about 20 to 65 instructions per call (+8 to 25% on a three-element array, about
1% on a thousand). That is the cost the existing Ruby `each` and `map` already pay without a
block. Blockless `count` gets cheaper because it no longer calls C at all.

On the reporting workload this came from (3,000 orders, filter, group by month, sum and count per
group, top customers by `sort_by { [-total, id] }`), this commit together with the `Array#<=>`
one takes instructions per iteration from 11.25M to 7.61M under ZJIT and from 11.59M to 8.06M
under YJIT (PGO+LTO builds of master and of this branch). The interpreter, where only the
`Array#<=>` commit applies, goes from 13.5M to 11.0M.

Wall clock: TODO before this leaves draft. Run `benchmark/array_sum_count.yml` with
benchmark-driver under `--yjit` and `--zjit` on a quiet machine.

### Prior art

Nothing upstream for `count` or `sum`. Precedents: #19627 (`Array#each_index` in Ruby), #19501
(`Integer#upto`; k0kubun: `with_jit` "should generally be considered as a last resort when the
slowdown from Ruby conversion is too significant"), #17864 (`:always_inline`), Shopify/ruby#493
(the 2023 plan to rewrite block-calling C methods in Ruby). These two stay under `with_jit`
because the interpreter would pay for the Ruby frame with nothing to gain.

### Tests

`test/ruby/test_array.rb`: `sum` with and without a block over Fixnum, Bignum, Float
(`[0.1] * 10`, `[1e100, 1.0, -1e100]`, infinities, NaN), Rational, Complex and String inputs with
seven `init` values, compared result and class; a block that clears or grows the array mid-sum;
`count` with symbol and falsy blocks; the warning's file and line, `-W0`, and a redefined
`Location#path`/`#lineno` that must not be called. CI runs `test_array.rb` under `--yjit` and
`--zjit`, which is where these reach the Ruby definitions.

A differential script (`research/reportagg/verify/diff_iterators.rb`, 3,000 generated arrays plus
fixed inputs at each hand-over point) prints byte-identical output (39,006 lines) on master and
this branch in the interpreter and under `--yjit`, `--zjit`, and both with a call threshold of 2.
