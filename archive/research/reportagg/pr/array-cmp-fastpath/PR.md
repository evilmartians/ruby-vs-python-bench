# Skip the recursion guard in Array#<=> for Integer and String elements

Branch: `array-cmp-fastpath` in `src/ruby-proposed` (one commit on master 8b26712bad).
Patch: `research/reportagg/pr/array-cmp-fastpath/0001-*.patch`. Not pushed, not filed.

## Title

Skip the recursion guard in Array#<=> for Integer and String elements

## Body

I was profiling a small reporting workload and `sort_by { |id, total| [-total, id] }` showed up as
the biggest single cost. Most of it wasn't the sort. It was `Array#<=>`: every comparison runs
inside `rb_exec_recursive_paired`, which looks up and updates a hash in thread-local state, and then
calls `<=>` on each element pair through `rb_funcallv`. In a macOS `sample` profile of that
workload, `rb_ary_cmp` and the recursion guard under it were 17% of the run.

Two Fixnums or two plain Strings can't recurse and can't run user code, so they don't need the
guard or the method call. This patch adds a loop in front of the guarded path that compares those
pairs directly. It only takes a pair when:

- both elements are Fixnums and `Integer#<=>` isn't redefined, or
- both elements have class `String` exactly (`RBASIC_CLASS(e) == rb_cString`, so a subclass or a
  string with a singleton class doesn't qualify) and `String#<=>` isn't redefined.

At the first other pair it returns `Qundef` and the existing code runs the whole comparison from
the start, so mixed arrays, floats, bignums, nested arrays and recursive arrays behave exactly as
before. The redefinition check is `CMP_OPTIMIZABLE`, which is the same `BOP_CMP` flag
`OPTIMIZED_CMP` uses; prepending a module with `<=>` to Integer or String sets it too (there's a test
for both).

Sorting by an array key is everyday Ruby (`sort_by { [a, b] }`, `max_by { [x, y] }`, `sort` on
arrays of pairs), so I think it's worth the 30 lines.

[Feature #13436](https://bugs.ruby-lang.org/issues/13436) / #1583 proposed a fast path in 2017 that
skipped the method call but kept the guard. It was closed without merging; nurse asked whether it
matters for real applications. The guard is the bigger half of the cost, which is why this version
skips it too.

### Tests

New tests in `test/ruby/test_array.rb`: mixed element types (Fixnum, Bignum, Float, NaN, String,
nested arrays, a recursive array), a String subclass and a singleton `<=>`, and redefined or
prepended `Integer#<=>` / `String#<=>` (in `assert_separately`).

### Benchmark

`benchmark/array_cmp.yml` (int pair, string pair, `sort_by` with a two-element key). I haven't run
it on a quiet machine yet, so no numbers here; I'll add benchmark-driver output before this leaves
draft.
