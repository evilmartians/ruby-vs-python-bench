# Rewrite Array#count in Ruby

`Array#count { }` is a C method, so YJIT and ZJIT can't inline its block: every element goes from compiled code to C, back into the VM, and into the block. This defines `count` in `array.rb` for every mode, as #19627 did for `Array#each_index`, and removes `rb_ary_count`.

```ruby
def count(obj = (obj_omitted = true; nil))
  Primitive.attr! :inline_block, :always_inline, :without_interrupts

  return Primitive.ary_count_obj(obj) unless obj_omitted
  return Primitive.cexpr!('LEN2NUM(RARRAY_LEN(self))') unless defined?(yield)
  # loop over rb_builtin_ary_at, counting truthy block results
end
```

`count(obj)` stays in C (`ary_count_obj`), with the "given block not used" warning. Blockless `count` returns the length without calling C.

It is defined outside `with_jit`, so `count` behaves the same with and without a JIT. The interpreter pays for that: blockless `count` and `count { }` are slower there (numbers below). I would like to know whether that cost is acceptable for this method, or whether `count` should go under `with_jit` like `each` and `map`.

### Two commits

1. **`rb_source_location` skips `<internal:` frames.** Since #20968 a backtrace shows a builtin Ruby method at its caller's line. `rb_warn` still took its `file:line:` prefix from the innermost frame, so `[1].count(1) { }` would warn at `<internal:array>:286`. This applies the #20968 rule to `rb_source_location`, with a fallback to the innermost frame when every frame is internal (boot). Any future warning from a builtin Ruby method gets its caller's line too.
2. **`count` in Ruby**, with `benchmark/array_count.yml` and tests.

### Real callers

- [`ActionView::Resolver#filter_and_sort_by_details`](https://github.com/rails/rails/blob/c8df2188c20fe8e3313dcaa2b01e8e698d783fb9/actionview/lib/action_view/template/resolver.rb#L248) runs `filtered_templates.count > 1` on every template lookup. ruby-bench calls it 12,078 times per `railsbench` iteration and 10,000 per `erubi-rails` iteration. It is blockless, so it gets cheaper under both JITs and costs the interpreter the Ruby frame.
- [`Journey::Route#score`](https://github.com/rails/rails/blob/c8df2188c20fe8e3313dcaa2b01e8e698d783fb9/actionpack/lib/action_dispatch/journey/route.rb#L181) runs `path.names.count { |k| supplied_keys.include?(k) }` for each candidate route when a URL is generated without a route name (`url_for(controller:, action:)`, `redirect_to` with a Hash): 100 calls per `shipit` iteration, 40 per `lobsters`.
- [`PostSerializer#reviewable_score_pending_count`](https://github.com/discourse/discourse/blob/e354c4782e423dbc51ca1fd352505f631a2db53e/app/serializers/post_serializer.rb#L672) in Discourse runs `reviewable_scores.count { |rs| rs.pending? }` per post.

`array_count_real_callers.yml`, attached to this PR, holds these three shapes. The patch doesn't add it to `benchmark/`.

### Numbers

benchmark-driver, patched i/s over master i/s, median of 5 runs. `-O3` builds of master 8b26712bad with and without this patch, macOS arm64 (M2 Pro). Other work shared the machine: each run started once the 1-minute load average had stayed under 3 for a minute, and it read 1.2 to 4.3 at the starts.

| `benchmark/array_count.yml` | interpreter | YJIT | ZJIT |
|---|---:|---:|---:|
| `orders.count { \|o\| o[:paid] }`, 3,000 Hashes | 0.60x | 0.91x | 2.32x |
| `[1, 2, 3].count { \|x\| x > 1 }` | 0.48x | 0.87x | 2.85x |
| `ints.count(7)`, 3,000 Integers | 1.00x | 1.00x | 0.98x |
| `[1, 2, 3].count` | 0.50x | 1.00x | 0.97x |

Here the call site is benchmark-driver's top-level loop, which stays in the interpreter in every mode, so these rows show `count` called from interpreted code. The real-caller shapes call `count` from a block, which the JITs compile:

| `array_count_real_callers.yml` | interpreter | YJIT | ZJIT |
|---|---:|---:|---:|
| ActionView, `filtered_templates.count > 1` over 100 lookups | 0.68x | 1.11x | 1.52x |
| `Journey::Route#score` over 5 routes | 0.86x | 1.12x | 1.26x |
| Discourse, `count { \|rs\| rs.pending? }` over 20 posts | 0.54x | 1.64x | 2.79x |

The interpreter is slower in every form except `count(obj)`. A blockless call goes from 10 to 20 ns. With a block the Ruby loop also costs more per element: a 3,000-element `count` with an empty block takes 80 µs against 68 on master (two runs of a plain timing loop). For the template lookup in `railsbench`, 12,078 blockless calls per iteration at about 10 ns more each come to about 0.12 ms per iteration in the interpreter (estimate).

ruby-bench (ad736c2) `railsbench`, run with its default harness: 10 warm-up and 20 measured iterations per process, 3 processes per build and mode, builds alternated, each process started after the same load gate (1.5 to 3.6 at the starts, 5.1 for the first). Mean ms per measured iteration, median of the 3 processes:

| `railsbench` | interpreter | YJIT | ZJIT |
|---|---:|---:|---:|
| master | 917 | 476 | 446 |
| patched | 907 | 478 | 453 |

The spread between processes of one build (up to 8%) is larger than these differences, so `railsbench` shows no change either way.

[TO MEASURE: ruby-bench --headline erubi-rails, lobsters, shipit, master vs patched, interpreter/YJIT/ZJIT]

Supplementary: instructions retired per call, `-O3` builds of the same commit, macOS arm64, `/usr/bin/time -l` over two loop counts.

| | interpreter | YJIT | ZJIT |
|---|---|---|---|
| `a.count` | 389 to 516 (+33%) | 160 to 134 (−16%) | 147 to 96 (−35%) |
| `a.count(2)`, 10 elements | 828 to 874 (+6%) | 592 to 612 (+3%) | 577 to 588 (+2%) |
| `a.count { }`, 1 element | 927 to 1,173 (+27%) | | |
| `a.count { }`, 10 elements | 5,442 to 5,650 (+4%) | 4,229 to 1,681 (−60%) | 4,320 to 1,101 (−75%) |

The interpreter's fixed cost is the method frame, the optional parameter and `defined?(yield)`: about 127 instructions per call. Per element the Ruby loop retires about as many instructions as `rb_yield` did, but it takes longer, as the timings above show. Under ZJIT a blockless `count` call site grows from 14 HIR instructions and 488 bytes to 26 and 580, and `count { }` from 14 and 516 to 43 and 1,184.

### Behaviour changes

In every mode, and the same as `each_index` today:

- `Array.instance_method(:count).parameters` is `[[:opt, :obj]]` (was `[[:rest]]`). `owner` and `arity` (−1) don't change.
- `source_location` is `["<internal:array>", line]` (was `nil`).
- `TracePoint` reports `:call` and `:return` for `count` (was `:c_call` and `:c_return`).
- Backtraces from inside the block are unchanged: the frame is hidden as for C methods [Bug #20968].

From the first commit: other users of `rb_source_location` (the location recorded for constants and `autoload`, `eval`'s default file name, `Dir.chdir`'s conflict warning) now name the caller instead of an `<internal:` frame when they run inside a builtin Ruby method. Called from user code, they are unchanged.

### Tests

`test/ruby/test_array.rb`: `count` with a Symbol block, falsy block values, `count(nil)`, and the warning's file and line from a top-level call and from inside a block of `Array#each` (two internal frames to skip), and no warning with `$VERBOSE = nil`.

`test_array`, `test_enum`, `test_enumerator`, `test_iterator`, `test_backtrace`, `test_yjit`, `test_zjit_cli`, `test_module`, `test_autoload`, `test_eval`, `test_exception`, `test_rubyoptions`, `test_dir`, `test_const`, `test_method` and `test_settracefunc`: 1,687 tests (1,690 with `--yjit`), 0 failures, in the interpreter, with `--yjit` and with `--zjit`, on master with only this patch. `btest` passes in all three modes. Two differential scripts print the same output as master in all three modes and with both JITs at call threshold 2: 850 arrays through three forms of `count` and through `sum`, and 3,000 generated arrays through `count`, `sum` and other Array iterators. No ZJIT snapshot test calls `Array#count`.

### Not included

`Array#sum` with a block has the same JIT problem. Defined in Ruby it costs the interpreter 18 to 39% per call, so it is left for a separate change.
