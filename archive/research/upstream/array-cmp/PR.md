# Draft PR (not filed)

## Title

Skip the recursion guard in Array#<=> while elements need no method call

## Body

I was profiling a small reporting workload and found that `sort_by { |id, total| [-total, id] }`
spent most of its time in `Array#<=>`, not in the sort.

Every `Array#<=>` call enters `rb_exec_recursive_paired`. That looks up the thread's recursion
hash, adds the pair, pushes a tag, and removes the pair again. Then it calls `<=>` on each element
pair through `rb_funcallv`. For a two-element key like `[-total, id]` that is about 1,800 machine
instructions per comparison. The comparison itself is two Fixnum compares.

The guard is only needed when an element's `<=>` can run Ruby code. Two Fixnums, two plain
Strings or two Floats can't. So this patch compares leading elements like that directly, before
entering the guard. At the first pair that needs a real `<=>` call, it enters the guard as before
and continues from that index. Inside the guarded loop the same check skips the method call for
later simple pairs.

A pair takes the direct path only when:

- both are Fixnums and `Integer#<=>` is not redefined,
- both are Strings of class String itself and `String#<=>` is not redefined. `STRING_P` checks
  `CLASS_OF(s) == rb_cString`, so a subclass or a string with a singleton method still gets its own
  `<=>` called, or
- both are Floats and `Float#<=>` is not redefined. This uses `rb_dbl_cmp`, the function
  `Float#<=>` returns for two Floats, so a NaN still gives `nil`.

The redefinition checks are the `BOP_CMP` flags `OPTIMIZED_CMP` already uses. Prepending a module
to String also sets the flag, and there is a test for it.

Return values don't change. I did not use `OPTIMIZED_CMP` itself, because it goes through
`rb_cmpint`, which raises on `nil` and turns any other non-zero result into -1 or 1.
`Array#<=>` has always returned the element's `<=>` result as is.

Recursion detection doesn't change either. The pair is pushed before the first element `<=>` that
can run Ruby code, the same as today. Elements compared before that can't observe the guard.

### Numbers

Instructions retired (`/usr/bin/time -l`, startup subtracted), per operation, master vs this patch:

| | master | patch |
|---|---:|---:|
| `[-1000, 5] <=> [-999, 5]` | 1,943 | 393 |
| two-String pair | 1,981 | 472 |
| two-Float pair | 1,980 | 432 |
| `[[1, 2], 3] <=> [[1, 3], 3]` | 3,948 | 2,096 |
| `sort_by { [-total, id] }`, 200 pairs | 3.55M | 1.00M |
| `[:a] <=> [:b]` (nothing to skip) | 2,126 | 2,215 |

The last row is the cost when nothing can be skipped: about 90 instructions, from the extra type
checks.

On the reporting workload this came from (3,000 orders, top 20 customers by
`sort_by { [-total, id] }`), instructions per run go from 15.2M to 13.0M in the interpreter, and
about 19% down with YJIT or ZJIT.

Wall clock: TODO, run `benchmark/array_cmp.yml` with benchmark-driver on a quiet machine before this leaves draft.

Feature #13436 (GitHub #1583) tried this in 2017 by skipping only the method call and keeping the guard. nurse
asked whether it matters for real applications. I measured that version too: it saves about 300 of
the 1,943 instructions. The guard is the other 1,250, which is why this version skips the guard
for leading simple elements.

### Tests

New tests in `test/ruby/test_array.rb`:

- `[x] <=> [y]` equals `x <=> y` for Fixnum, Bignum, Float (NaN, -0.0, infinity), Strings in
  different encodings, Symbols, nil and mixed types, as the first element and after a tie
- recursive arrays, including recursion through a nested array
- a String subclass and a String with a singleton `<=>`
- `Integer#<=>`, `Float#<=>` and a prepended `String#<=>` redefined (in `assert_separately`)
- an element `<=>` that clears both arrays

They pass on master too. They pin the current behavior.

`benchmark/array_cmp.yml` has the microbenchmarks.
