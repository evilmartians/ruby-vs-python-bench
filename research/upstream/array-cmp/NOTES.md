# Array#<=> fast path: notes

Master 8b26712bad (`src/ruby-fresh`). Patched copy: `src/ruby-arycmp` (an APFS clone of
`src/ruby-fresh`, generated paths rewritten from `ruby-fresh` to `ruby-arycmp` so its build cannot
write into the original tree). Files here:

| File | What |
|---|---|
| `array-cmp.patch` | the patch: `array.c`, new tests in `test/ruby/test_array.rb`, `benchmark/array_cmp.yml` (`git diff` against 8b26712bad) |
| `microbench.rb` | microbenchmark cases, for instruction counts or wall clock |
| `reportagg.rb` | runs ReportAggregate from `web/ruby/workloads.rb` N times, prints the checksum |
| `PR.md` | PR description draft |

## Verdict on each part of the claim

1. **"Array#<=> always enters the recursion guard and calls <=> through method dispatch per
   element": true.** `rb_ary_cmp` calls `rb_exec_recursive_paired(recursive_cmp, ...)` for every
   pair of distinct arrays, and `recursive_cmp` calls `rb_funcallv(e1, id_cmp, 1, &e2)` for every
   element. There is no type check before either.
2. **"17% of ReportAggregate": consistent with instruction counts.** ReportAggregate does 1,460
   `Array#<=>` calls per run (counted with a prepended counter), all decided by the first element.
   The `sort_by` is 3.55M of 15.24M instructions per run (23%). At about 1,830 instructions per
   comparison (1,943 measured, minus 110 of loop overhead), `Array#<=>` itself is about 2.7M, 17.5%
   of the run. I did not reproduce the earlier `sample` profile; the instruction share matches it.
3. **"A fast-path patch made the workload about 19% faster": instructions down 14.8% in the
   interpreter, 19% with YJIT, 20% with ZJIT.** See the table below. Wall clock: not measured, see the wall
   clock section.
4. **"The reviewer found that STRING_P plus CMP_OPTIMIZABLE(STRING) bypasses a String subclass
   that overrides <=>": false.** `STRING_P` in `internal/compar.h` is
   `RB_TYPE_P(s, T_STRING) && CLASS_OF(s) == rb_cString`. A subclass instance has a different
   class, and a string with a singleton method has a singleton class, so neither takes the fast
   path. The new tests `test_CMP_string_subclass` and `test_CMP_string_singleton_method` check
   both. A mutated build that used `RB_TYPE_P(e, T_STRING)` instead fails them (see "Do the tests
   catch wrong patches").
5. **"Passed test_array.rb": true for my patch.** I did not have the earlier patch.

## Where the instructions go

`rb_exec_recursive_paired` (thread.c `exec_recursive`) per call: `rb_frame_last_func()`, the
thread's recursion hash lookup by method name symbol, `recursive_check` (an ident-hash lookup),
`recursive_push` (`rb_hash_aset`), `EC_PUSH_TAG` and `EC_EXEC_TAG` (setjmp), then
`recursive_pop` (`rb_hash_delete_entry`). Then one `rb_funcallv` per element.

Split for `[-1000, 5] <=> [-999, 5]`, instructions per call including about 110 of loop and
`opt_send` overhead:

| Build | instructions | |
|---|---:|---|
| master | 1,943 | |
| guard kept, element call skipped (the #1583 approach) | 1,640 | the method call is about 300 |
| this patch | 393 | the guard is about 1,250 |

So the guard is about 80% of the cost. Skipping only the call, as #1583 did, saves 3.4% on
ReportAggregate (15.24M to 14.72M); skipping the guard too saves 14.8%.

## How other core methods handle the guard

- `Array#==` and `Array#eql?` also always enter `rb_exec_recursive_paired`. They skip identical
  elements (`*p1 != *p2`) and use `rb_equal`/`rb_eql`, which try `rb_equal_opt`/`rb_eql_opt`
  (the VM's BOP-checked fast paths) before a method call. They still pay for the guard. The same
  idea would apply to them; not in this patch.
- `Array#hash` has no per-call guard any more. `ary_hash_values` calls `rb_hash` on each element,
  and `obj_any_hash` (hash.c) enters `rb_exec_recursive_outer_mid` only when the element's `hash`
  is not a basic method. That is the precedent this patch follows: enter the guard only around a
  call that can run Ruby code.

## The patch

`ary_cmp_elt_opt(e1, e2)` returns the `<=>` result without a call, or `Qundef`:

- both `FIXNUM_P` and `CMP_OPTIMIZABLE(INTEGER)`: compare the tagged values, -1/0/1, which is
  what `Integer#<=>` returns for two Fixnums;
- both `STRING_P` (exact class String, see above) and `CMP_OPTIMIZABLE(STRING)`:
  `INT2FIX(rb_str_cmp(e1, e2))`, which is what `String#<=>` returns for two Strings
  (`rb_str_cmp_m`), including the encoding tie-break;
- both `RB_FLOAT_TYPE_P` and `CMP_OPTIMIZABLE(FLOAT)`: `rb_dbl_cmp(a, b)`, which is exactly what
  `flo_cmp` returns for two Floats, including `nil` for a NaN and 0 for `0.0 <=> -0.0`.

`rb_ary_cmp` runs that over the leading elements without the guard. At the first `Qundef` it
enters `rb_exec_recursive_paired` and `recursive_cmp` continues from that index (passed in a small
struct, the same way `hash.c` passes `(VALUE)&data`). `recursive_cmp` also tries
`ary_cmp_elt_opt` before `rb_funcallv`, so simple pairs after a complex one skip the call.

### Why not `OPTIMIZED_CMP`

`OPTIMIZED_CMP` returns an `int` through `rb_cmpint`. That raises on `nil` (`[1] <=> ["a"]` must
return `nil`), raises on NaN (`rb_float_cmp` goes through `ensure_cmp`), and turns any non-zero
`<=>` result into -1 or 1. `Array#<=>` returns the element's result as is (a custom `<=>`
returning `:custom` comes back as `:custom`, and the existing behaviour is now pinned by a test).
kyanagi's suggestion on #1583 wraps `rb_cmpint` to catch `nil`, but still normalizes other
values.

### Why each check is enough

- **Redefinition.** `CMP_OPTIMIZABLE(X)` reads the `BOP_CMP` redefinition flag, the one
  `OPTIMIZED_CMP`, `Array#max`/`#min` and the VM's `opt_*` instructions read. It is set when
  `<=>` is defined on Integer, String or Float, and when a module with `<=>` is prepended
  (`rb_vm_check_redefinition_by_prepend`). Tested in `assert_separately`, after a first call has
  already taken the fast path.
- **Subclasses and singletons.** Fixnums and Floats can't have them (Float has no allocator and
  refuses singleton methods; `OPTIMIZED_CMP` and `opt_lt` rely on the same fact). Strings are
  checked by exact class.
- **Refinements.** `rb_funcallv` from C ignores refinements, so master already ignores a refined
  `String#<=>` here. The fast path gives the same answer.
- **Recursion.** The fast path runs no Ruby code, so nothing inside it can re-enter
  `Array#<=>`. The pair is pushed onto the recursion list before the first element `<=>` that can
  run Ruby code, exactly as on master, so anything that could observe the guard still sees it.
  Nested arrays go through the guard (they are never fast-path pairs). Recursive arrays,
  including recursion through a nested array, are tested.
- **Mutation during comparison.** Only Ruby code can mutate the arrays, and it runs only in the
  guarded loop, which is unchanged: it fixes `len` on entry and reads with `rb_ary_elt`
  (bounds-checked). Tested with an element `<=>` that clears both arrays.
- **GC.** The fast loop does not allocate (`rb_str_cmp` and `rb_dbl_cmp` don't), so no GC or
  compaction can run inside it; elements are re-read with `RARRAY_AREF` each iteration anyway.
- **Threads and Ractors.** The fast loop does not release the GVL and has no interrupt check,
  like `Array#==`'s identity loop. `rb_funcallv` to a C method had no interrupt check either. The
  redefinition flags are global and read without a lock everywhere else. Arrays shared between
  Ractors are frozen, and `rb_str_cmp` may cache a coderange on a string, which `String#<=>` does
  today.
- **Bignums, Rationals, Symbols, nil, mixed types.** Not fast-path pairs; they take the guarded
  method call as before. Symbol has no `BOP_CMP` flag; adding it would need
  `rb_method_basic_definition_p` or a new flag, so I left it out.

### Cost when nothing can be skipped

`[:a] <=> [:b]`: 2,126 instructions on master, 2,215 patched (+89, +4%), from the extra type
checks before entering the guard. `[:a, 1] <=> [:a, 2]` is a wash (2,421 vs 2,215), because the
Integer pair inside the guard skips its call.

## Do the tests catch wrong patches

Variant builds of the patched `array.c` (binaries `src/ruby-arycmp/ruby-<name>`), each run
against the 18 `/CMP/` tests of the patched `test_array.rb` (`RUBY` set to the variant, so the
`assert_separately` child runs it too):

| Variant | Change | Result |
|---|---|---|
| `mut-anystring` | `RB_TYPE_P(e, T_STRING)` instead of `STRING_P` | 4 failures: `test_CMP_string_subclass`, `test_CMP_string_singleton_method` |
| `mut-noredef` | all `CMP_OPTIMIZABLE` checks removed | 2 failures: `test_CMP_redefined_element_cmp` |
| `mut-floatcmp` | Float through `rb_float_cmp` (what `OPTIMIZED_CMP` does) | 2 errors: `ArgumentError: comparison of Float with 1.0 failed` on NaN |
| `guardonly` | fast check only inside the guard (the #1583 shape) | used for the cost split above |
| `nooptinguard` | no fast check inside the guard | `sym1` 2,184 vs 2,196 patched, `sym2` 2,480 vs 2,198: the in-guard check costs about 12 instructions and saves about 280 when a simple pair follows a complex one |

The unpatched master binary passes all 18 (242 assertions), as does the final patched one.

## Instruction counts

`/usr/bin/time -l`, instructions retired, startup subtracted (N=0 run), per operation. Taken
while another benchmark rerun was timing on the machine; instruction counts don't depend on load
(repeat runs agree within 0.5%).

| microbench.rb case | master | patch | change |
|---|---:|---:|---:|
| int2 `[-1000, 5] <=> [-999, 5]` | 1,943 | 393 | -80% |
| int2tie (differs at index 1) | 2,277 | 420 | -82% |
| str2 | 1,981 | 472 | -76% |
| mixed `[7, "beta"]` | 2,313 | 501 | -78% |
| float2 | 1,980 | 432 | -78% |
| nested `[[1, 2], 3]` | 3,948 | 2,096 | -47% |
| sym1 `[:a] <=> [:b]` | 2,126 | 2,215 | +4% |
| sym2 `[:a, 1] <=> [:a, 2]` | 2,421 | 2,215 | -9% |
| int10tie (10 equal Integers first) | 5,282 | 672 | -87% |
| sortby (200 pairs, `[-total, id]`) | 3,551,168 | 1,003,602 | -72% |
| sort (200 two-Integer arrays) | 3,283,817 | 752,017 | -77% |
| max (200 two-Integer arrays) | 384,692 | 75,696 | -80% |

The empty loop is 118 instructions per iteration in both builds; it is included in the rows above.

ReportAggregate (`reportagg.rb`, per run, checksum 855153012 in both builds):

| Mode | master | patch | change |
|---|---:|---:|---:|
| interpreter (3 repeats, N=200 minus N=0) | 15.20M / 15.23M / 15.27M | 12.98M / 12.96M / 12.99M | -14.8% |
| `--yjit` (N=1000 minus N=200) | 12.05M | 9.75M | -19.1% |
| `--zjit` (N=1000 minus N=200) | 11.91M | 9.50M | -20.3% |

## Wall clock

Not measured. The benchmark rerun had finished by 13:13 (`pgrep` empty), but the machine stayed
at load average 20 to 32 on 10 cores from other agents' builds and test runs, and my interleaved
wall-clock A/B script was refused by the session's permission check. So every number here is
instructions retired. To get wall clock on a quiet machine, run `microbench.rb int2 3000000`,
`microbench.rb sortby 3000` and `reportagg.rb 1000` with both binaries, alternating, 5 or more
rounds, and report the load average. Instructions are a decent proxy for this change because it
removes work (hash operations, a setjmp, a method call) instead of moving it to memory or
branches, but the earlier "19% faster" claim is still unverified in seconds.

## Tests

Built with `taskpolicy -b nice -n 19 make -j4`.

- `make test-all TESTS="ruby/test_array.rb ruby/test_enum.rb ruby/test_comparable.rb"`:
  633 tests, 26,069 assertions, 0 failures, 0 errors. (A first run under background priority had
  one timeout in `TestEnumerable#test_reverse_each_memory_corruption`, an `assert_normal_exit`
  with a 10 s limit, at load average near 30; it passed on the rerun. `test_sort.rb` does not exist
  in this tree; sort tests live in `test_array.rb` and `test_enum.rb`.)
- `make btest`: 2,161 of 2,162 under background priority. The one failure was
  `test_yjit_30k_methods.rb` hitting its 180 s timeout while compiling 30,000 methods at the
  lowest priority. Rerun at normal priority: passes in 2 s.
- The 18 `/CMP/` tests in the patched `test_array.rb` also pass on unpatched master (run with the
  master binary): they pin current behaviour, they don't change it.

New tests (`test/ruby/test_array.rb`, after `test_CMP`):

- `test_CMP_elements_match_element_cmp`: `[x] <=> [y]` and `[0, x] <=> [0, y]` equal `x <=> y`
  for 33 pairs: Fixnum edges, Bignum, Float (NaN, -0.0, infinity), Integer vs Float, Strings
  (including same bytes in different encodings), Symbols, nil, mixed.
- `test_CMP_recursive`, `test_CMP_nested`, `test_CMP_custom_element`
- `test_CMP_string_subclass`, `test_CMP_string_singleton_method`
- `test_CMP_redefined_element_cmp` (`assert_separately`): Integer, a prepended String, Float.
- `test_CMP_resize_in_element_cmp`

## Prior upstream work

- **Feature #13436 / GitHub #1583** (Shizuo Fujita, April 2017), "Improve performance of
  Array#<=> with Fixnum/String elements". A Fixnum and String check inside `recursive_cmp`,
  guard kept. Claimed about 7.5x on 1,000-element arrays (where the guard is paid once and the
  per-element call dominates). nurse (May 2017): "I don't know this affects real world
  application's performance." ko1 approved with "no strong opinion but no objections." kyanagi
  (November 2023) suggested an `OPTIMIZED_CMP`-based variant like #8809. The author closed it
  without a comment on 2026-07-23. Never merged. The Redmine ticket is reported as still open
  (bugs.ruby-lang.org blocks automated fetches, so I read it through search results and the
  ruby-core mail archive at blade.ruby-lang.org/ruby-core/80688).
- **GitHub #8809** (kyanagi, merged 2026-03-06): `OPTIMIZED_CMP` in `r_less` (Range). Same
  idea for a caller where raising on incomparable values is acceptable.
- **Bug #13447** (same author, 2017): a similar fast path for `rb_eql`.
- **GitHub #8674** (open since 2023): fewer `<=>` calls in `Array#max`/`#min` for mixed types.
- Open Feature #22446 PRs (#19306, #20921: numeric `sort`/`sort_by`) do not touch `rb_ary_cmp`.
- `research/reportagg/pr/array-cmp-fastpath/PR.md` (another agent, same day, `src/ruby-proposed`):
  same core idea. Differences from mine: it restarts the guarded comparison from index 0 after a
  fallback (I continue from the index), leaves out Float (`rb_dbl_cmp` makes Float exact, NaN
  included), and does not use the fast check inside the guarded loop. Its claim that the guard is
  the bigger half of the cost matches my split (about 1,250 of 1,550 saved instructions).

## Where the remaining cost is

After the patch, `int2` is 393 instructions, of which about 118 is the loop. The rest is the
`opt_send_without_block` dispatch to `Array#<=>`, `rb_check_array_type`, and the C frame. In
`sort_by`, `sort_by_cmp` (enum.c) calls `OPTIMIZED_CMP`, which for arrays falls to
`rb_funcallv(a, id_cmp, ...)` and then `rb_cmpint`. A further step would be to call
`rb_ary_cmp` directly from `sort_by_cmp`/`sort_2` when both are plain Arrays and `Array#<=>` is
not redefined, but Array has no `BOP_CMP` flag, so that needs `rb_method_basic_definition_p` or a
new flag. Not in this patch.
