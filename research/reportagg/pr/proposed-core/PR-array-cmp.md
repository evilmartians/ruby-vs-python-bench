# Skip the recursion guard in Array#<=> while elements need no method call

Draft, not filed. Branch `proposed-core` in `src/ruby-proposed` (on master 8b26712bad), commit 1 of 3.
Patch: `0001-Skip-the-recursion-guard-in-Array-for-Integer-String.patch` in this folder.
Microbenchmark: `benchmark/array_cmp.yml` (in the patch).

This reconciles the two earlier versions: the guard skip and exact-class String check from
`pr/array-cmp-fastpath`, and the resume-at-index and Float handling from
`research/upstream/array-cmp/array-cmp.patch`. No element pair is compared twice.

## Title

Skip the recursion guard in Array#<=> while elements need no method call

## Body

`sort_by { |id, total| [-total, id] }` spends most of its time in `Array#<=>`, not in the sort.

Every `Array#<=>` call enters `rb_exec_recursive_paired`: it looks up the thread's recursion
hash, adds the pair, pushes a tag (setjmp), and removes the pair again. Then it calls `<=>` on each
element pair through `rb_funcallv`. For a two-element key like `[-total, id]` that is about 1,900
machine instructions per comparison, for two Fixnum compares.

The guard is only needed around an element `<=>` that can run Ruby code. Two Fixnums, two
instances of String itself or two Floats can't, when their `<=>` is not redefined. So this patch
compares leading pairs like that directly, without the guard. At the first pair that needs a real
`<=>` call it enters the guard as before and continues from that index, so no pair is compared
twice. Inside the guarded loop the same check skips the method call for later simple pairs.

A pair takes the direct path only when:

- both are Fixnums and `CMP_OPTIMIZABLE(INTEGER)`;
- both have `RBASIC_CLASS(e) == rb_cString` and `CMP_OPTIMIZABLE(STRING)`. A String subclass or a
  string with a singleton class still gets its own `<=>` called. The result is
  `INT2FIX(rb_str_cmp(e1, e2))`, which is what `String#<=>` returns for two Strings, encoding
  tie-break included;
- both are Floats and `CMP_OPTIMIZABLE(FLOAT)`. The result is `rb_dbl_cmp(a, b)`, the function
  `Float#<=>` returns for two Floats, so a NaN gives `nil` and `0.0 <=> -0.0` gives 0.

The redefinition checks are the `BOP_CMP` flags `OPTIMIZED_CMP` uses. Prepending a module with
`<=>` to Integer, String or Float sets them too.

Return values don't change. I didn't use `OPTIMIZED_CMP` itself: it goes through `rb_cmpint`, which
raises on `nil` and turns any non-zero result into -1 or 1, while `Array#<=>` returns the element's
`<=>` result as is (a custom `<=>` returning `:custom` comes back as `:custom`).

Recursion detection doesn't change either. The pair is pushed before the first element `<=>` that
can run Ruby code, as today. Nothing compared before that can observe the guard, mutate the
arrays or allocate.

### Numbers

Instructions retired per operation (`/usr/bin/time -l`, startup subtracted), interpreter, `-O3`
builds of the same commit:

| | master | this patch |
|---|---:|---:|
| `[-1000, 5] <=> [-999, 5]` | 1,922 | 363 |
| two-String pair | 1,999 | 468 |
| two-Float pair | 1,981 | 436 |
| `[7, "beta"] <=> [7, "betb"]` | 2,327 | 495 |
| 10 equal Integers, then a difference | 5,309 | 670 |
| 10 equal Integers, then a Symbol pair | 5,501 | 2,510 |
| `[[1, 2], 3] <=> [[1, 3], 3]` | 3,958 | 2,129 |
| `[:a, 1] <=> [:a, 2]` | 2,439 | 2,225 |
| `[:a] <=> [:b]` (nothing to skip) | 2,135 | 2,223 |
| `sort_by { [-total, id] }`, 200 pairs | 3.57M | 1.01M |

The last row but one is the cost when nothing can be skipped: about 90 instructions, from the type
checks. An earlier version of this patch restarted the guarded loop from index 0 after a
fallback; it cost 5,728 on the "10 equal Integers, then a Symbol pair" row, more than master.

On the reporting workload this came from (3,000 orders, top 20 customers by
`sort_by { [-total, id] }`), this patch alone takes instructions per iteration in the interpreter
from 15.9M to 13.0M (18%) on `-O3` builds.

Wall clock: TODO before this leaves draft. Run `benchmark/array_cmp.yml` with benchmark-driver
on a quiet machine.

### Prior art

Feature #13436 / GitHub #1583 (2017) skipped only the per-element method call and kept the guard.
nurse asked whether it matters for real applications; it was closed unmerged in July 2026. That
version saves about 300 of the ~1,900 instructions; the guard is the other ~1,250, which is why
this one skips the guard for leading simple pairs. #8809 used `OPTIMIZED_CMP` in `Range`, where
raising on incomparable values is acceptable.

### Tests

New tests in `test/ruby/test_array.rb` (they pass on master too, so they pin current behavior):

- `[x] <=> [y]` and `[0, x] <=> [0, y]` equal `x <=> y` for Fixnum edges, Bignum, Float (NaN,
  -0.0, infinities), Integer vs Float, Strings in different encodings, Symbols, nil, mixed types
- mixed prefixes (`[1, :a, 2] <=> [1, :a, 3]`, a String pair after a Symbol, length tie-break)
- recursive arrays, including recursion through a nested array
- a String subclass and a String with a singleton `<=>`
- `Integer#<=>`, `Float#<=>` and a prepended `String#<=>` redefined, in `assert_separately`
- an element `<=>` that clears both arrays mid-comparison

A differential script (`research/reportagg/verify/diff_array_cmp.rb`: 35 values heavy on Float
edge cases, every pair in six positions, plus sort, sort_by, max and min) prints byte-identical
output on master and on this patch, in the interpreter and under `--yjit` and `--zjit`.
