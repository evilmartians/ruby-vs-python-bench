# Skip the recursion guard in Array#<=> for Integer, String and Float elements

Every call to `Array#<=>` enters `rb_exec_recursive_paired`. That is a lookup of the thread's recursion hash, an insert and a delete, and a tag push (setjmp). Then it calls `<=>` on each element pair through `rb_funcallv`. For a key like `[-total, id]` this costs about 1,900 instructions per comparison, for two Fixnum compares.

Feature #13436 (GitHub #1583, 2017) skipped the per-element method call and kept the guard. That saves about 300 of the 1,900 instructions; the guard is about 1,250. nurse asked whether it matters for real applications, and #1583 was closed in July 2026. This patch also skips the guard. Real callers are listed below.

### What it does

The guard is needed only around an element `<=>` that can run Ruby code. A pair takes a direct path, with no method call and no guard, when:

- both are Fixnums and `CMP_OPTIMIZABLE(INTEGER)`;
- both have `RBASIC_CLASS(e) == rb_cString` and `CMP_OPTIMIZABLE(STRING)`. A String subclass or a string with a singleton class still gets its own `<=>`. The result is `INT2FIX(rb_str_cmp(e1, e2))`, the same as `String#<=>`, including the encoding tie-break;
- both are Floats and `CMP_OPTIMIZABLE(FLOAT)`. The result is `rb_dbl_cmp(a, b)`, the same as `Float#<=>`: a NaN gives `nil`, and `0.0 <=> -0.0` gives 0.

These are the `BOP_CMP` checks that `Array#sort` (through `OPTIMIZED_CMP`) and `Array#max`/`#min` use today. I did not use `OPTIMIZED_CMP` itself. It goes through `rb_cmpint`, which raises on `nil` and maps any result to -1 or 1. `Array#<=>` returns the element's `<=>` result as is.

There are two loops on purpose. `rb_ary_cmp` compares the leading direct pairs without the guard. At the first pair that needs a method call, it enters the guard, and `recursive_cmp` continues from that index, so no pair is compared twice. `recursive_cmp` uses the same check for later pairs, so in `[:a, 1] <=> [:a, 2]` the Integers still skip the call. The pair of arrays is pushed before the first element `<=>` that can run Ruby code, as today. Code before that point cannot see the guard, change the arrays or allocate.

### Real callers

Rails applications sort by an array key once or more per page:

- GitLab sorts every job of a pipeline stage by [`CommitStatus#sortable_name`](https://github.com/gitlabhq/gitlabhq/blob/d7b9a6176ab4e279465ba3ee09922cde2b74de47/app/models/commit_status.rb#L343-L347) in [`Ci::Group.fabricate`](https://github.com/gitlabhq/gitlabhq/blob/d7b9a6176ab4e279465ba3ee09922cde2b74de47/app/models/ci/group.rb#L26), once per stage on every pipeline graph load. Keys look like `["rspec unit ", 3, "/", 28]`, so every pair takes the direct path.
- Discourse sorts reactions by [`[-count, id]`](https://github.com/discourse/discourse/blob/e354c4782e423dbc51ca1fd352505f631a2db53e/plugins/discourse-reactions/lib/discourse_reactions/reactions_serializer_helpers.rb#L250) (Integer, String) once per post on every topic page.
- Forem sorts reaction categories by [`[-count, position]`](https://github.com/forem/forem/blob/4a8138dd3405be257463a0b29043a527cca776ea/app/models/concerns/reactable.rb#L121) once per story card in every feed.
- Rails ranks templates by four Integers in [`Resolver#find_best_by_details`](https://github.com/rails/rails/blob/c8df2188c20fe8e3313dcaa2b01e8e698d783fb9/actionview/lib/action_view/template/resolver.rb#L235) when more than one template matches, and `ServerTiming` sorts events by [`[time, -duration]`](https://github.com/rails/rails/blob/c8df2188c20fe8e3313dcaa2b01e8e698d783fb9/actionpack/lib/action_dispatch/middleware/server_timing.rb#L85) (Floats).

No ruby-bench headline benchmark exercises `Array#<=>`. `mail` calls it once per message. So there is no ruby-bench table for this change.

### Numbers

benchmark-driver, patched i/s over master i/s, median of 5 runs. `-O3` builds of master 8b26712bad with and without this patch, macOS arm64 (M2 Pro). Other work shared the machine: each run started once the 1-minute load average had stayed under 3 for a minute, and it was 1.2 to 4.1 at the starts.

| `benchmark/array_cmp.yml` | interpreter | YJIT | ZJIT |
|---|---:|---:|---:|
| `int`: `[-1000, 5] <=> [-999, 5]` | 6.88x | 6.87x | 6.73x |
| `int_tie` | 7.80x | 7.84x | 7.83x |
| `string` | 6.55x | 6.41x | 6.44x |
| `float` | 6.81x | 6.91x | 6.87x |
| `mixed`: `[7, "beta"] <=> [7, "betb"]` | 7.17x | 7.22x | 7.25x |
| `symbol`: `[:a, 1] <=> [:a, 2]` | 1.09x | 1.09x | 1.10x |
| `long_int`: 100 equal Integers, then a deciding pair | 9.05x | 9.19x | 9.02x |
| `long_int_then_symbol` | 6.20x | 6.20x | 6.23x |
| `sort_by_pair`: 200 pairs, `sort_by { \|id, total\| [-total, id] }` | 3.55x | 3.63x | 3.69x |
| `sort_pairs` | 4.17x | 4.16x | 4.14x |
| `max_pair` | 5.33x | 5.30x | 5.27x |

`int` goes from 82 ns to 12 ns per comparison in the interpreter. In `symbol` the Symbols still take the guarded path; the Integers after them don't.

| `array_cmp_real_callers.yml` | interpreter | YJIT | ZJIT |
|---|---:|---:|---:|
| GitLab, `sort_by { sortable_name(n) }` over 154 job names | 1.41x | 1.54x | 1.47x |
| GitLab, the same keys presplit, `sort` | 3.36x | 3.29x | 3.30x |
| Discourse reactions, 20 posts | 1.82x | 1.96x | 2.11x |
| Forem reaction categories, 25 articles | 1.34x | 1.38x | 1.48x |
| `ServerTiming`, 60 events, Float keys | 2.96x | 3.11x | 3.22x |
| ActionView template rank, 3 keys of 4 Integers | 2.66x | 3.37x | 5.79x |

The first GitLab row includes building the keys (a regexp `split` and `to_i` per piece), which the patch doesn't change.

`array_cmp_real_callers.yml`, attached to this PR, holds the call shapes above, copied from their source. The patch adds only `benchmark/array_cmp.yml`.

Supplementary: instructions retired per operation, interpreter, `-O3` builds of the same commit, macOS arm64, `/usr/bin/time -l` with startup subtracted.

| | master | patched |
|---|---:|---:|
| `[-1000, 5] <=> [-999, 5]` | 1,922 | 363 |
| `[7, "beta"] <=> [7, "betb"]` | 2,327 | 495 |
| 10 equal Integers, then a Symbol pair | 5,501 | 2,510 |
| `[:a] <=> [:b]` (nothing to skip) | 2,135 | 2,223 |
| `sort_by { [-total, id] }`, 200 pairs | 3.57M | 1.01M |

When nothing can be skipped, the type checks cost about 90 instructions. A Symbol pair could take the direct path too. Symbol has no `BOP_CMP` flag, so it would need `rb_method_basic_definition_p`. I left that out.

### Behaviour changes

- `TracePoint` `:c_call` and `:c_return` events for `Integer#<=>`, `String#<=>` and `Float#<=>` no longer fire for these element pairs. `Array#sort` and `Array#max`/`#min` already skip these calls in the same way.
- Return values, exceptions and recursion detection do not change.

### Tests

New tests in `test/ruby/test_array.rb`. They pass on master too, so they pin the current behaviour:

- `[x] <=> [y]` and `[0, x] <=> [0, y]` equal `x <=> y` for Fixnum edges, Bignum, Float edges (NaN, -0.0, infinities), Strings in different encodings and mixed types;
- mixed prefixes, nested and recursive arrays, a String subclass and a String with a singleton `<=>`;
- redefined `Integer#<=>` and `Float#<=>` and a prepended `String#<=>`, in `assert_separately`, and an element `<=>` that clears both arrays.

A differential script compares 35 values, most of them Float edge cases, in every pair and in six positions, plus `sort`, `sort_by`, `max` and `min`. Its output is identical on master and with this patch, in the interpreter, with `--yjit` and with `--zjit`. A second script runs 3,000 generated arrays through `<=>` and `sort_by` on pair keys, in the same three modes and with both JITs at call threshold 2. It also gives identical output. Both scripts ran on a build of master with only this patch, as did `test_array`, `test_enum` and `test_backtrace` (657 tests, 0 failures) and `btest` in all three modes.
