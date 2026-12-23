# Define Array#count, #sum, #each_with_index and #group_by in Ruby for the JITs

Branch: `ruby-iterators` in `src/ruby-proposed` (on master 8b26712bad).
Patches: `research/reportagg/pr/ruby-iterators/000*.patch`. Not pushed, not filed.

## Title

Define Array#count, #sum, #each_with_index and #group_by in Ruby for the JITs

## Body

`array.rb` already swaps `Array#each`, `#map`, `#select` and `#find` for Ruby definitions under
`with_jit`, so YJIT and ZJIT can call or inline the block instead of going C, then VM, then JIT for
every element. I'd like to do the same for four more block-taking methods that show up a lot in
reporting code: `count`, `sum`, `each_with_index` and `group_by`.

I found these profiling a workload that filters orders, groups them by month and sums totals. With
ZJIT, the blocks called from these C methods were the biggest remaining cost outside the hash
lookups: YJIT counted about a million `interp_return` exits per 120 runs, an average of 22
instructions in JIT code between them. `each_with_index` with a `break` in the block also unwinds
through the C frame with setjmp/longjmp; once the Ruby version is inlined, ZJIT turns that `break`
into a jump.

Each definition follows the existing pattern (`rb_builtin_basic_definition_p` check,
`Primitive.attr! :inline_block, :always_inline, :c_trace, :without_interrupts`, the
`rb_builtin_ary_*` primitives) and only runs the plain block form. Everything else goes to the code
that runs today:

- `count`: `count(obj)` and the blockless form call `rb_ary_count`, so the "given block not used"
  warning and the `count(obj)` path are unchanged.
- `sum`: the Ruby loop only adds Fixnum block values to a Fixnum `init`, through a primitive that
  does what `rb_ary_sum` does (no call to `Integer#+`). At the first value that isn't a Fixnum, or a
  total that would leave Fixnum range, it hands over to `rb_ary_sum`'s own loop, which I split out
  as `ary_sum_from` so it can resume at that element with the running total. So Floats still get
  Kahan-Babuska summation (`([0.1] * 10).sum { _1 } == 1.0`), and Rationals, Bignums, Complex and
  `init`'s `#+` behave exactly as before. The blockless form and a non-Fixnum `init` call
  `rb_ary_sum` directly.
- `each_with_index` and `group_by` come from Enumerable, which iterates with `#each`. The Array
  versions run only when `#each` is still `Array#each` (checked per call), there's a block, and
  (for `each_with_index`) no arguments. Otherwise they call `super`, which is the Enumerable method
  itself, so enumerators, sizes, arguments and subclasses that override `#each` behave the same.
  `group_by` adds each element with the body of `group_by_i` from enum.c, so keys go through
  `rb_hash_aref`/`rb_hash_aset` as before (string keys are still duped and frozen).

One visible difference I'd like a view on: under a JIT, `Array.instance_method(:each_with_index)`
and `:group_by` are now owned by Array, not Enumerable. A monkeypatch of
`Enumerable#each_with_index` made after boot would no longer reach arrays when a JIT is on. The
alternative is to define these two outside `with_jit`, like `Array#each_index` (#19627), so the
owner is the same with or without a JIT. I'm happy to do that if the interpreter numbers are fine.

### Tests

`test/ruby/test_array.rb` gets differential tests that compare `sum` with and without a block over
Fixnum, Bignum, Float (including `[0.1] * 10`, `[1e100, 1.0, -1e100]`, infinities and NaN),
Rational, Complex and String inputs with several `init` values, a block that clears or grows the
array mid-sum, `count` with symbol and falsy blocks, and `each_with_index` / `group_by` with
arguments, without a block, with `break`, and on a subclass that overrides `#each`. The existing
`test_array.rb`, `test_enum.rb` and `test_enumerator.rb` cover the rest, and CI runs them under
`--yjit` and `--zjit`.

### Benchmark

`benchmark/array_block_iterators.yml` (and `research/reportagg/bench/array_block_iterators.rb`).
Not run on a quiet machine yet.
