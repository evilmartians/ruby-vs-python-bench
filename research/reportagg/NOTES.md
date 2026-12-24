# ReportAggregate through proposed upstream patches

Lane: make the patched-Ruby ReportAggregate result correct and ready to send upstream.
Written December 22, 2026. No timing runs: the machine was timing another round, so every
speed figure below is a deterministic estimate (instructions retired per iteration from
`/usr/bin/time -l`) or a JIT stats count, and is labelled so. Everything here is a proposed patch,
not Ruby 4.1, until it is merged.

## Merge-ready subset: `proposed-core` (added later on December 22)

After the adversarial review, the three patches were cut down to what the reviewer judged
mergeable. Branch `proposed-core` (in `src/ruby-proposed-core`, mirrored into
`src/ruby-proposed`), on master 8b26712bad, three commits, nothing pushed:

1. `94bfd35` **`Array#<=>` without the recursion guard while elements need no method call.**
   One patch from the two earlier ones: exact-class String check (`RBASIC_CLASS(e) ==
   rb_cString`), the `BOP_CMP` redefinition checks, Float kept (`rb_dbl_cmp`, which is what
   `Float#<=>` returns for two Floats), and at the first pair that needs a real `<=>` the guarded
   loop resumes at that index, so no pair is compared twice. "10 equal Integers, then a Symbol
   pair": 5,501 instructions on master, 5,728 with the old restart-from-0 patch, 2,510 now.
2. `2bc1ded` **`Array#count` and `#sum` in Ruby under `with_jit` (review's "PR A").** Array
   defines both in C, so the owner doesn't change. `each_with_index` and `group_by` are out.
   `ary_sum_from` is `ALWAYS_INLINE` so blockless `rb_ary_sum` compiles like before (the old
   split cost +6 to 22% on `big.sum`). The `count(obj) { }` warning reads the caller's location
   through a new `rb_ec_caller_source_location` (vm_backtrace.c) and calls no
   `Location#path`/`#lineno`. The two ZJIT snapshots that use a blockless `Array#sum` are updated.
3. `e4f2c76` **ZJIT skewed-megamorphic static type**, with the two doc comments rewritten.

Each patch applies alone on 8b26712bad, and all three apply in order on upstream 8c579c076a.
PR drafts and `git format-patch` output: `pr/proposed-core/PR-*.md`, `pr/proposed-core/000*.patch`.

Builds (exactly the lane's recipes, scripts copied to `core/` with only the prefix and paths
changed; build trees in `core/build-*`, `core/src` links to `src/ruby-proposed-core`):

| Path | Recipe |
|---|---|
| `opt/ruby-master-proposed-core` | `core/build.sh o3` (configure line of `ruby-master-fresh`) |
| `opt/ruby-master-proposed-core-pgo` | `core/chain.sh`: `build.sh pgo-gen`, `train.sh` (same list as `ruby-master-pgo`), `build.sh pgo` |

The existing `opt/ruby-master-proposed*` are untouched.

### Instructions retired per iteration (estimates, not times)

`verify/insns.sh` (ReportAggregate N 20/220, Router N 5/45), `core/insns_py.sh` for Python, all
in one sitting (`core/out/insns-*.txt`). Repeat runs of the same config differ by 1 to 3%.

| Build | ReportAggregate `--zjit` | ReportAggregate `--yjit` | Router `--zjit` | Router `--yjit` |
|---|---:|---:|---:|---:|
| stock `ruby-master-pgo` | 11,253,303 | 11,592,448 | 40,425,603 | 38,335,758 |
| `ruby-master-proposed-pgo` (all three old patches) | 6,904,054 | 7,645,463 | 22,649,119 | 24,097,386 |
| **`ruby-master-proposed-core-pgo` (merge-ready)** | **7,608,651** | **8,064,001** | **40,846,884** | **39,037,332** |
| Python main (PGO+LTO), for scale | 7,071,003 | | 39,527,440 | |

- **ReportAggregate: the merge-ready set keeps 84% of the ZJIT win** (4.35M fewer instructions
  per iteration with all patches, 3.64M with `proposed-core`) **and 90% of the YJIT win**. The
  missing 0.7M under ZJIT is `each_with_index` and `group_by`. `proposed-core-pgo --zjit` retires
  about 8% more instructions per iteration than Python (7.61M against 7.07M); the full set was 2%
  fewer. Instructions per iteration are not times: IPC differs between Ruby and Python.
- **Router: the merge-ready set keeps none of the win.** It came from the Ruby `each_with_index`
  (and the ZJIT fix acting on it); `proposed-core` is within run-to-run spread of stock on both
  JITs. So Router stays where it was against Python (about equal instructions, Python ahead on
  time in earlier rounds).
- Same picture on the `-O3` builds (`core/out/insns-o3*.txt`): ReportAggregate `--zjit` 12.80M
  stock, 7.91M core (old full set 7.15M); `--yjit` 12.94M and 8.48M; interpreter 15.89M and
  13.04M (the interpreter has only the `Array#<=>` patch, so that is its share, 18%). Router
  `--zjit` 44.30M and 44.64M.
- `proposed-core-pgo` interpreter ReportAggregate: 11,045,874.

### Tests (all in `core/build-o3`, `RUBY_TEST_TIMEOUT_SCALE=4`, logs in `core/out/`)

`core/run_tests.sh` (the lane's runner plus `test_backtrace.rb`): `test_array`, `test_enum`,
`test_enumerator`, `test_iterator`, `test_backtrace`, `test_yjit`, `test_zjit_cli`.

| Mode | Result |
|---|---|
| interpreter | 973 tests, 39,951 assertions, 0 failures, 0 errors, 1 skip |
| `--yjit` | 976 tests, 39,994 assertions, 0 failures, 0 errors, 1 skip |
| `--zjit` | 973 tests, 39,951 assertions, 0 failures, 0 errors, 1 skip |
| `btest` interpreter / `--zjit` / `--yjit` | PASS 2,162 / 2,162 / 2,159 |
| `make zjit-test` (`core/build-zjit-dev`, `--enable-zjit=dev`, cargo-nextest) | 2,460 run, 2,460 passed, 1 skipped |

- `TestBacktrace#test_caller_limit_cfunc_iseq_no_pc` passes under both JITs now that `group_by`
  is out. The first `make zjit-test` failed exactly the two expected snapshots
  (`out/zjit-test-1.log`); after the update all pass (`out/zjit-test-2.log`), including the new
  `test_inlined_skewed_megamorphic_receiver_uses_static_type`. Snapshots were filled in from
  insta's pending file by hand (no `cargo-insta` here). Homebrew `cargo` ran through the
  scratchpad wrapper from the zjit-receiver-type lane.
- PGO training run: 5,213 tests, 0 failures, 0 errors (`core/train.log`).
- Differentials (`out/checksums-o3.txt`): `verify/diff_iterators.rb` (3,000 cases) is
  byte-identical to `ruby-master-fresh` (reference regenerated and unchanged) in the interpreter,
  `--yjit`, `--zjit`, and both JITs at call threshold 2. New `verify/diff_array_cmp.rb` (35 values
  heavy on NaN, -0.0, infinities, subnormals, Float vs Integer/Bignum/Rational; every pair in six
  positions; sort, sort_by, max, min) is byte-identical too, which settled keeping Float.
- Checksums: all 8 web workloads match under interpreter, `--yjit`, `--zjit` on
  `ruby-master-proposed-core`, both at 1 iteration against CPython (`check.sh`) and at 30
  iterations against the known values (`core/check_warm.sh`): 48 of 48.
- `ruby-master-proposed-core-pgo` (`core/out/checksums-pgo.txt`): checksums 48 of 48, both
  differentials identical under interpreter, `--yjit`, `--zjit`, `btest` PASS 2,162; the build
  log has no profile-mismatch warnings.
- Hand checks, same output as stock under all three modes: a blockless `sum`/`count` inside a
  method called with a block doesn't yield to the caller's block; warning file and line; a
  redefined `Location#path` is not called; `Array.prepend` of `sum` with `super`; arity errors.

### Still open

- **Blockless `sum` and `count(obj)` still cost more than C under a JIT**, from the Ruby frame
  plus one builtin call: per call +21 (ZJIT) to +52 (YJIT) instructions for `[1, 2, 3].sum`,
  +39 to +66 for `sum(0)`, +23 to +32 for `count(obj)`; about 1% on a 1,000-element `sum`.
  Blockless `count` got cheaper. The block forms are 50 to 70% cheaper on both JITs
  (`core/out/micro2.txt`, `bench/array_sum_count_insns.rb`). Trimming further would need
  `Primitive.mandatory_only?` or a leaf builtin; not tried. Reviewers may still object.
- Under a JIT, `TracePoint` reports `:call` for `count`/`sum` where C reports `:c_call` (as for
  `Array#each` on master).
- The Router gain, and 0.7M per ReportAggregate iteration, need `each_with_index`/`group_by`,
  which the review ruled out as defined. The route the review left open is defining them outside
  `with_jit` (like `each_index`, #19627) so the owner is the same with and without a JIT, and
  checking the interpreter cost.
- No wall-clock numbers, by design. The three `benchmark/*.yml` files are unrun.
- The ZJIT commit's own share wasn't isolated (no build without it).
- `test_yjit.rb` / `test_zjit_cli.rb` ran only in the three modes asked (no call-threshold=1
  runs this time).

## Short answer

- **The three changes are now core Ruby code on master 8b26712bad, not a `-r` monkeypatch**, in
  `src/ruby-proposed` (branch `proposed`), built as `opt/ruby-master-proposed` (plain `-O3`, the
  same configure line as `opt/ruby-master-fresh`). PGO+LTO build: see "Builds".
- **Every point the reviewer raised is fixed** (table below). The Ruby `Array#sum` returns
  exactly what C `Array#sum` returns for every input type, because it only adds Fixnums itself
  and hands the rest to C's own loop from the element at hand.
- **The ReportAggregate gain does not need `--zjit-inline-threshold=200`.** With plain `--zjit`
  the patched build retires 7.15M instructions per iteration against 12.83M on stock master
  (44% fewer); the flag makes it 7.34M. The new methods carry `:always_inline`, which bypasses the
  threshold, as `Array#each` does on master.
- **Estimate, not a measurement:** in the throttled December 22 round the old prelude config
  (7.13M instructions per iteration) ran 195 ms against Python's 231 ms and stock Ruby's ~316 ms.
  The new build retires the same number of instructions with no flag, so it should land near
  195 ms. The measurement agent should time `ruby-proposed-zjit` to confirm.
- **Router gets the same treatment for free**: 45.7M to 28.4M instructions per iteration under
  ZJIT (38% fewer), side exits 27,960 to 0, because `each_with_index` with `break` no longer
  unwinds through C. By Ruby's own ms-per-instruction ratio that is roughly 160 ms against
  Python's ~211 ms. Also an estimate.
- Checksums: all eight web workloads match under interpreter, `--yjit` and `--zjit` (24 of 24).
  A differential check of 3,000 generated inputs gives byte-identical output to stock master
  under every JIT mode.

## The reviewer's five points

| Point | What changed |
|---|---|
| 1. `Array#sum` lost Kahan-Babuska and Rational/init semantics | The Ruby loop only adds Fixnum block values to a Fixnum `init`, through a primitive that does what C does (no `Integer#+` call). At the first other value, or a total past Fixnum range, it calls `ary_sum_resume`, which continues `rb_ary_sum`'s own loop (split out as `ary_sum_from`) from that element with the running total. Blockless calls and any non-Fixnum `init` call `rb_ary_sum` directly. `([0.1]*10).sum { _1 } == 1.0`, `[1e100, 1.0, -1e100].sum { _1 } == 1.0`. |
| 2. `Array#<=>` fast path let String subclasses through | It already used `STRING_P`, which is `CLASS_OF(s) == rb_cString`, but it now spells it out: `RBASIC_CLASS(e) == rb_cString` for both elements (a subclass or a string with a singleton class falls back), Fixnums by `FIXNUM_P`. Redefinition is checked with `CMP_OPTIMIZABLE(INTEGER)` / `CMP_OPTIMIZABLE(STRING)`, the `BOP_CMP` flags; tests cover `class Integer; def <=>` and `String.prepend` of a `<=>`. |
| 3. It was a `-r` monkeypatch | Moved into `array.rb` under `with_jit`, with the master pattern: `rb_builtin_basic_definition_p` guard, `undef` for methods Array defines in C, `Primitive.attr! :inline_block, :always_inline, :c_trace, :without_interrupts`, `rb_builtin_ary_at_end` / `rb_builtin_ary_at` / `rb_builtin_fixnum_inc`. |
| 4. Port the fixes to 8b26712bad | Done; both apply unchanged in content. Upstream master (8c579c076a, Dec 22) still has the unpatched ZJIT match arm and the unguarded `rb_ary_cmp`. |
| 5. Does the win survive without `--zjit-inline-threshold=200`? | Yes, see "Inlining flag" below. |

## Builds

| Path | What |
|---|---|
| `src/ruby-proposed` | `cp -c -R` of `src/ruby-variants/src` (clean master 8b26712bad). Branch `proposed` is what is built (fixup commits; its tree is identical to `proposed-clean`). |
| `src/ruby-proposed-branches` | `cp -c -R` copy used to squash fixups without touching the build tree. Holds the final branches; see "Branches". |
| `opt/ruby-master-proposed` | `research/reportagg/build.sh o3`: the `-O3` configure line of `ruby-master-fresh`, under `taskpolicy -b nice -n 19`, `make -j4`. Built at commit 4e21271 (tree identical to the final `proposed-clean` except test files). |
| `opt/ruby-master-proposed-pgo` | `build.sh pgo-gen`, `train.sh`, `build.sh pgo`: the exact recipe of `research/build.md` (ThinLTO, `-fprofile-instr-use`, `rb_cv_symbol_prefix=_`, `-Wl,-export_dynamic`), retrained on the patched source with the same test list. Only difference: `test_array.rb` in the training list is master's copy (`train-tests/`), so the tests these patches add don't shape the profile. Built and checked; see "PGO build" at the end. |

`research/reportagg/src` is a symlink to `src/ruby-proposed`, so build directories see the source
as `../src`, the same relative path as the `ruby-variants` builds (PGO matches functions by it).

## Inlining flag: stats and instruction counts

Instructions retired per steady-state iteration, `(insns at 220 iterations - insns at 20) / 200`,
`web/ruby/harness.rb ReportAggregate`, on the efficiency cores (`verify/insns.sh`, raw lines in
`out/insns-*.txt`). Deterministic estimates, not times; IPC differs between configs and languages,
so compare Ruby builds with each other.

| Config | Insns per iteration |
|---|---|
| stock master `--zjit` | 12,825,646 |
| stock master `--zjit --zjit-inline-threshold=200` | 12,856,901 |
| stock master `--yjit` | 12,919,555 |
| stock master, interpreter | 16,184,110 |
| old `zjitfix-ruby --zjit -r jit_prelude.rb` (3732ab9a9f) | 7,530,840 |
| old same, `--zjit-inline-threshold=200` (the 195 ms config) | 7,129,221 |
| **proposed `--zjit`** | **7,146,595** |
| proposed `--zjit --zjit-inline-threshold=200` | 7,344,226 |
| proposed `--zjit --zjit-inline-budget=0` | 7,013,695 |
| proposed `--zjit --zjit-inline-threshold=200 --zjit-inline-budget=0` | 7,223,846 |
| proposed `--yjit` | 7,877,196 |
| proposed, interpreter | 13,175,774 |
| stock `--yjit --yjit-c-builtin` (every iterator in C) | 14,189,657 |
| proposed `--yjit --yjit-c-builtin` (only the `Array#<=>` patch active) | 11,017,368 |
| Python main (PGO+LTO), for scale only | 7,148,828 |

Reading it:

- **`Array#<=>` is about 3M instructions per iteration**: 14.19M to 11.02M with all iterators in
  C, and 16.18M to 13.18M in the interpreter, where the Ruby iterators don't exist.
- **The Ruby iterators are the other 2 to 3M under a JIT.**
- **The ZJIT receiver-type patch does nothing for ReportAggregate**: its dynamic sends are the
  same 2,640 per 120 runs as stock (2,400 of them the `top.each { |id, total| }` auto-splat).
  It matters for Router (below) and for any inlined method with a polluted profile.

ZJIT stats, 120 measured runs after 30 warm-up (`out/fresh-zjit*.txt`, `out/proposed-zjit*.txt`):

| | stock `--zjit` | proposed `--zjit` | proposed `--zjit` + `inline-threshold=200` |
|---|---|---|---|
| C methods called (not inlined) | 3,720 (`Array#sum` 2,880, `count`, `group_by`, ...) | 600 (`sort_by`, `sort`, `keys`, `transform_values`, `Hash.new`) | 600 |
| `rb_vm_yield_with_cfunc` (C iterator yielding) | 213,120 | 0 | 0 |
| block calls from JIT code | 1,602,452 (most entered from C) | 1,602,332 (all direct from JIT) | 1,602,241 |
| new primitive calls | | `ary_sum_fixnum_add` 426,240, `ary_group_by_add` 213,120 | same |
| dynamic sends | 2,640 | 2,640 | 2,640 |
| side exits | 0 | 0 | 0 |
| checksum | 855153012 | 855153012 | 855153012 |

The methods themselves are inlined at the default threshold (`:always_inline`). The blocks are not
inlined in either setting: ZJIT rejects them with `budget_exceeded` because `run` is large. Only
`--zjit-inline-budget=0` inlines them (11 block sites, 1.7M inlined block sends over the run), and
that saves another 0.13M instructions per iteration. The threshold flag itself adds nothing here.

## Router, the same patches

`web/ruby` Router, 40 iterations (`out/insns-router.txt`), and stats over 30 runs:

| | stock `--zjit` | proposed `--zjit` | stock `--yjit` | proposed `--yjit` |
|---|---|---|---|---|
| insns per iteration | 45,703,791 | 28,404,542 | 44,680,928 | 30,287,240 |
| side exits (`exception_handler`, the `break`) | 27,960 | 0 | | |
| `rb_vm_yield_with_cfunc` | 705,840 | 0 | | |

Python main: 38,964,000 instructions per Router iteration. Python led Router (~211 vs ~252 to
261 ms), so this is worth timing; it may flip.

## Correctness

- **Checksums** (`out/checksums-o3.txt`): all eight web workloads under interpreter, `--yjit`,
  `--zjit`, against CPython main: 24 of 24 match. ReportAggregate 855153012, TextProcessing
  123286811, SessionSign 3114018251.
- **Differential check** (`verify/diff_iterators.rb`): 3,000 generated arrays mixing Fixnums,
  Bignums at the Fixnum edges, Floats (NaN, infinities, `0.1`, `1e100`), Rationals, Complex,
  Strings, nil, Symbols and nested arrays, with nine `init` values; prints the value and class (or
  exception) of `sum` with and without blocks (identity, doubling, Float-producing), `count` in all
  three forms, `each_with_index` with and without `break`, `group_by`, `<=>` and a `sort_by` on
  pair keys; plus fixed inputs that hit each hand-over point in the Ruby `sum`. Output on the
  patched build is byte-identical (39,006 lines) to stock master's C implementations under:
  interpreter, `--zjit`, `--zjit --zjit-call-threshold=2`, `--zjit --zjit-inline-threshold=200`,
  `--yjit`, `--yjit --yjit-call-threshold=2`.
- **Edge behaviour checked by hand** (same output as stock): arity errors for `sum`, `count`,
  `group_by`; `each_with_index(1)` returns an Enumerator; backtraces through `sum`; the "given
  block not used" warning for `count(obj) { }` names the caller's line (a first version printed
  `<internal:array>:370`; fixed with `ary_count_obj`), and `-W0` silences it.
- **One visible difference, same as for `Array#each` on master:** with a JIT on, `TracePoint`
  reports `:call` for these four methods where stock reports `:c_call`.
- **Tests**: see "Test results" at the end.

## Branches and PR texts (local only, nothing pushed)

In `src/ruby-proposed-branches` (final) and mirrored in `src/ruby-proposed`:

| Branch | Commits on master 8b26712bad | PR text |
|---|---|---|
| `array-cmp-fastpath` | 1: `array.c`, tests, `benchmark/array_cmp.yml` | `pr/array-cmp-fastpath/PR.md` |
| `zjit-skewed-megamorphic-static-type` | 1: `zjit/src/hir.rs` and a HIR snapshot test in `zjit/src/hir/opt_tests.rs` | `pr/zjit-skewed-megamorphic/PR.md` |
| `ruby-iterators` | 2: `array.c` + `array.rb`; tests + `benchmark/array_block_iterators.yml` | `pr/ruby-iterators/PR.md` |
| `proposed-clean` | merge of the three; tree identical to the built `proposed` | |

Patches exported with `git format-patch` next to each PR.md. Microbenchmarks (not run):
`bench/array_cmp.rb`, `bench/array_block_iterators.rb`, `bench/zjit_skewed_megamorphic.rb`, and the
two `benchmark/*.yml` files in the branches for benchmark-driver.

### Upstream search (GitHub ruby/ruby PRs, Shopify/ruby issues, December 22)

- `Array#<=>`: [ruby/ruby#1583](https://github.com/ruby/ruby/pull/1583) /
  [Feature #13436](https://bugs.ruby-lang.org/issues/13436) (2017) skipped the method call but kept the
  recursion guard; closed unmerged in July 2026 after nurse asked about real-world impact. Our
  version skips the guard, which is most of the cost. Related open work on sorting:
  [ruby/ruby#20921](https://github.com/ruby/ruby/pull/20921) (Laminar Sort for numeric `sort_by` keys,
  [Feature #22446](https://bugs.ruby-lang.org/issues/22446)); it does not cover array keys.
- ZJIT receiver type: nothing found. The `SkewedMegamorphic` variant came from
  [ruby/ruby#15032](https://github.com/ruby/ruby/pull/15032) (2025), whose doc comment says it "may be
  optimized in the future". Related: [Shopify/ruby#1099](https://github.com/Shopify/ruby/issues/1099)
  (polymorphic fallbacks on Rails are mostly lost profiles).
- Ruby iterators: none for `count`, `sum`, `each_with_index`, `group_by`. Precedents and
  maintainer guidance: [#19627](https://github.com/ruby/ruby/pull/19627) (`Array#each_index` in Ruby,
  outside `with_jit`), [#19501](https://github.com/ruby/ruby/pull/19501) (`Integer#upto`; k0kubun:
  `with_jit` "should generally be considered as a last resort when the slowdown from Ruby conversion
  is too significant"), [#19787](https://github.com/ruby/ruby/pull/19787) (`downto` aligned with C),
  [#19625](https://github.com/ruby/ruby/pull/19625) (`Integer#step`, closed for lack of a benchmark
  win), [#17864](https://github.com/ruby/ruby/pull/17864) (`:always_inline`),
  [Shopify/ruby#493](https://github.com/Shopify/ruby/issues/493) (the 2023 plan to rewrite
  block-calling C methods in Ruby), [Shopify/ruby#1094](https://github.com/Shopify/ruby/issues/1094)
  (yield with mismatched params, the auto-splat case still open). bugs.ruby-lang.org blocks
  automated fetches, so tracker tickets beyond those linked from GitHub weren't searched.

Upstream reviewers will likely ask two things, which the PR text raises itself: whether
`each_with_index` and `group_by` should be defined outside `with_jit` (per k0kubun's guidance; under
`with_jit` the method owner becomes Array only when a JIT is on), and for benchmark numbers on
ruby-bench headline benchmarks, which we couldn't run today.

## For the measurement agent

Add to `bench/run_candidates.py` (paths from `ROOT`):

```python
PROPOSED = rb("ruby-master-proposed")          # 8b26712bad + 3 proposed patches, -O3
PROPOSED_PGO = rb("ruby-master-proposed-pgo")  # same, PGO+ThinLTO (research/build.md recipe)
"ruby-proposed-zjit":      ruby([PROPOSED, "--zjit"]),
"ruby-proposed-yjit":      ruby([PROPOSED, "--yjit"]),
"ruby-proposed-pgo-zjit":  ruby([PROPOSED_PGO, "--zjit"]),
"ruby-proposed-pgo-yjit":  ruby([PROPOSED_PGO, "--yjit"]),
```

No `-r`, no inline flag. Compare with `ruby-fresh-zjit` (same commit, stock) and `ruby-pgo-zjit`.
Time all eight web workloads, not only ReportAggregate: the patches touch every `Array#sum`,
`count`, `each_with_index`, `group_by` and `<=>` call. Report as "Ruby master + proposed patches
(not merged)".

## Fairness

- The workload files are unchanged. These are runtime changes a Ruby release could ship; until
  merged they are proposed patches, and the result is a projection, never "Ruby 4.1".
- The Python side is untouched. CPython main has its own unmerged speedups nobody applied here.
- The `-O3` build is like-for-like with `ruby-master-fresh`; the PGO build with `ruby-master-pgo`.

## Test results

All in `build-o3` (the `-O3` tree of `opt/ruby-master-proposed`), run with the test runners
directly under `taskpolicy -b nice -n 19` (`verify/run_tests.sh`, log `out/tests-o3.log`). Test
files: `test/ruby/test_array.rb`, `test_enum.rb`, `test_enumerator.rb`, `test_iterator.rb`,
`test_yjit.rb`, `test_zjit_cli.rb` (there is no `test_zjit.rb` on this commit).

| Mode | Result |
|---|---|
| interpreter | 928 tests, 35,927 assertions, 0 failures, 1 error (timeout, below) |
| `--yjit` | 931 tests, 35,968 assertions, 0 failures, 2 errors (timeouts, below) |
| `--zjit` | 928 tests, 35,928 assertions, 0 failures, 0 errors |
| `--zjit --zjit-call-threshold=1` | 928 tests, 0 failures, 1 error (timeout) |
| `--yjit --yjit-call-threshold=1` | 931 tests, 0 failures, 1 error (timeout) |
| `btest`, interpreter | PASS all 2,162 |
| `btest --zjit` | PASS all 2,162 |
| `btest --yjit` | PASS all 2,159 |

- **The errors are timeouts from a loaded machine** (load average 50 to 60 during the runs):
  `TestEnumerable#test_reverse_each_memory_corruption` (a 10 s limit on a subprocess that walks
  `ObjectSpace` 1,000 times) and once `TestYJIT#test_invalidate_after_failed_block_series`. Both
  pass when run alone. The `reverse_each` body takes 16.9 s on stock master and 19.1 s on the
  patched build under the same load, single runs, so it is over the limit on both; no assertion
  failed.
- An earlier run had 2 failures in the new `test_CMP_redefined`: `assert_separately` saw a
  "method redefined" warning on stderr. The test now sets `$VERBOSE = nil` around the
  redefinition; rerun passes (8 tests, 76 assertions).
- **ZJIT Rust test**: `test_inlined_skewed_megamorphic_receiver_uses_static_type` (built with
  `cargo build --tests` against `libminiruby.a`, the way `make zjit-test` does, then the test binary
  run per test). Without the `hir.rs` change the inlined call is
  `Send v12, :length # SendFallbackReason: Send: megamorphic call site`
  (`out/zjit-test-unpatched.log`); with it, `ArrayLength`. The snapshot is filled in and passes.
  The 101 existing ZJIT tests whose names mention polymorphic, megamorphic or receiver pass, each
  in its own process (`out/zjit-test-related.txt`). The full ZJIT suite (2,461 tests) wasn't run:
  `cargo-nextest` isn't installed, and the Homebrew `cargo` here needs
  `DYLD_FALLBACK_LIBRARY_PATH` pointed at llhttp to start at all.

## PGO build

`opt/ruby-master-proposed-pgo`, built by `chain.sh` (`build.sh pgo-gen`, `train.sh`,
`build.sh pgo`). The training run (`make test-all` on the instrumented build, same list as
`research/build.md`) had 5,213 tests, 0 failures, 7 timeout errors under the same load; the
profile (`pgo.profdata`, 3.98 MB, the `ruby-variants` one is 3.98 MB too) merged and the build
reported no profile mismatch warnings.

- Checksums (`out/checksums-pgo.txt`): 24 of 24 match under interpreter, `--yjit`, `--zjit`.
- `verify/diff_iterators.rb --zjit`: byte-identical to stock master.
- `btest`, interpreter: PASS all 2,162.

Instructions per ReportAggregate iteration against stock `opt/ruby-master-pgo` (same commit, same
recipe; `out/insns-pgo.txt`; estimates, not times):

| | stock PGO | proposed PGO |
|---|---|---|
| `--zjit` | 11,261,276 | 7,103,469 |
| `--yjit` | 11,649,544 | 7,633,431 |
| interpreter | 13,495,037 | 11,230,946 |

PGO trims stock ZJIT by 1.6M instructions per iteration (12.83M to 11.26M) but the patched ZJIT
by only 0.04M (7.15M to 7.10M): with the iterators in Ruby, most of the loop is JIT code that PGO
doesn't touch. So expect the PGO build to help the patched Ruby less than it helps stock.

## TextProcessing and SessionSign

These patches don't touch them. Instructions per iteration under `--zjit`, stock against proposed
(`out/insns-other.txt`, 40-iteration difference): TextProcessing 104.8M and 106.2M, SessionSign
57.6M and 56.9M, inside run-to-run spread. Their checksums match on both builds.

## Defining `count`/`sum` in Ruby outside `with_jit` (December 22, 2026, later)

The design review asked what defining `Array#count` and `#sum` in Ruby unconditionally would
cost the interpreter, as `each_index` was in ruby/ruby#19627, since that would remove every
JIT-mode difference. A second, JIT-focused review asked to delete the C block path for `count`
(k0kubun on #19501: `with_jit` is a last resort, judged on `--headline` benchmarks), to treat
`count` and `sum` separately, to try plain Ruby `total + value` in `sum`, to report compile cost,
and to settle the warning-location helper. Instruction counts only; no timings.

### What was built (`research/reportagg/always/`, `-O3`, configure line of `ruby-master-fresh`)

All on master 8b26712bad with patches 1 and 3 of `proposed-core`, so only patch 2 differs.

| Build | Source (worktree, branch) | Patch 2 |
|---|---|---|
| `opt/ruby-master-fresh` | stock | none (C `count`/`sum`) |
| `opt/ruby-master-proposed-core` | `src/ruby-proposed-core` | current patch 2, `with_jit` |
| `opt/ruby-master-countsum-always` (A) | `src/ruby-countsum-always`, `count-sum-always` | both in Ruby, unconditional, no `:c_trace`; C `rb_ary_count` and both method definitions deleted; `sum` keeps the per-element primitive `ary_sum_fixnum_add` |
| `opt/ruby-master-countsum-always-b` (B) | `src/ruby-countsum-always-b`, `count-sum-always-b` | as A, but `sum` is plain Ruby: `return ary_sum_resume(...) unless Integer === value; total += value` |
| `opt/ruby-master-count-always` (C) | `src/ruby-count-always`, `count-always` | `count` only, unconditional; `sum` stays C as on master |

How master defines these now: `each_index` is unconditional Ruby with
`:inline_block, :always_inline, :without_interrupts` (no `:c_trace`) and its C function is gone;
`each`, `map`, `select`, `find` are under `with_jit` with `:c_trace`, after
`rb_builtin_basic_definition_p`. A and B follow `each_index` exactly. `sum(init = 0)` passes
`init` to C even when omitted: `rb_ary_sum` gives the same result for `argc == 0` and an explicit
Fixnum 0 (only `finish_exact_sum`'s `z` flag differs, and it is a no-op on a Fixnum 0), so the
`init_omitted` local is gone. Reference diffs: `always/variant-a-count-sum-primitive.diff`,
`always/variant-b-sum-plain-ruby.delta-over-a.diff`.

### Instructions per call (estimates, `always/insns.sh`, `bench/array_sum_count_insns2.rb`)

Per-operation difference of `/usr/bin/time -l` instructions over two N, loop overhead included
(about 118 per iteration in the interpreter). Two runs of stock differ by up to 3%, so treat
anything under 3% as noise. Full tables: `always/out/insns-*.tsv`, joined by `always/table.rb`.

| Case | Mode | stock | `with_jit` | unconditional (A = C for `count`) | B (plain `+`) |
|---|---|---:|---:|---:|---:|
| `count`, any size | interp | 389 | 395 | **516 (+33%)** | 516 |
| | YJIT | 160 | 131 (−18%) | 134 (−16%) | 134 |
| | ZJIT | 147 | 96 (−35%) | 96 (−35%) | 96 |
| `count(2)`, 10 elements | interp | 828 | 830 | 874 (+6%) | 874 |
| | YJIT / ZJIT | 592 / 577 | 627 / 601 | 612 / 588 | same |
| `count { }`, 1 element | interp | 927 | 926 | 1,173 (+27%) | 1,175 |
| `count { }`, 10 | interp | 5,442 | 5,441 | 5,650 (+4%) | 5,651 |
| `count { }`, 1000 | interp | 499,188 | 498,765 | 503,590 (+1%) | 503,344 |
| `count { }`, 10 | YJIT | 4,229 | 1,685 (−60%) | 1,681 | 1,682 |
| | ZJIT | 4,320 | 1,102 (−75%) | 1,101 | 1,099 |
| `sum`, 0 elements | interp | 398 | 399 | **552 (+39%)** | 549 |
| `sum`, 10 Integers | interp | 583 | 600 | 731 (+25%) | 730 |
| `sum`, 10 Floats | interp | 945 | 955 | 1,101 (+17%) | 1,100 |
| `sum`, 1 Integer | YJIT / ZJIT | 208 / 196 | 258 / 219 | 276 / 239 | 273 / 241 |
| `sum`, 1000 Integers | all | 14,559 / 14,290 / 14,301 | +0% | −6 to −7% | −7% |
| `sum { }`, 10 Integers | interp | 5,221 | 5,213 | **6,276 (+20%)** | **8,718 (+67%)** |
| `sum { }`, 1000 Integers | interp | 470,686 | 471,390 | 557,572 (+18%) | 777,034 (+65%) |
| `sum { }`, 10 Integers | YJIT | 4,228 | 1,990 (−53%) | 1,978 (−53%) | 2,176 (−49%) |
| | ZJIT | 4,327 | 1,560 (−64%) | 1,536 (−65%) | **1,136 (−74%)** |
| hexapdf shape `sum { \|x\| x * 0.5 }`, 3 | interp | 2,758 | 2,741 | 3,109 (+13%) | 3,556 (+29%) |
| same, 10 | interp | 8,065 | 8,057 | 8,400 (+4%) | 8,845 (+10%) |
| same, 3 | YJIT | 1,839 | 1,678 (−9%) | 1,676 (−9%) | 1,726 (−6%) |
| | ZJIT | 1,866 | 1,653 (−11%) | 1,658 (−11%) | 1,574 (−16%) |

- **Unconditional is not within noise in the interpreter at the call level.** A blockless
  `count` costs 127 more instructions per call (+33% of the measured operation), blockless `sum`
  150 more, a one-element block form about 240 more. Per element the Ruby loop costs about what
  C's `rb_yield` does for `count` (+1% at 1,000) and 18% more for `sum` (the per-element
  primitive). The fixed cost is the Ruby method frame: a user-level probe on stock master puts
  a no-parameter Ruby method at 255 instructions against 308 for the C `count` call, then +119
  for the optional parameter and +109 for `defined?(yield)` (`putnil; defined; branchunless`).
  A `DEFINED_YIELD` fast path in the `defined` instruction saved only 32 of those 109 (tried,
  reverted). `Primitive.mandatory_only?` can't take the frame away: the mandatory-only ISEQ keeps
  only the required parameters as locals, so it can't hold the block loop.
- **At the benchmark level the `count` cost is small.** The traced headline callers
  (`research/real-callers/NOTES.md`) are blockless `count` 12,078 times per `railsbench`
  iteration and 10,000 per `erubi-rails` iteration: about 1.5M extra interpreter instructions per
  iteration, a few hundredths of a percent of an iteration (estimate). Under both JITs the same
  calls get cheaper (−16% YJIT, −35% ZJIT per call).
- **`sum` is the expensive one, and its largest caller gains little.** hexapdf calls
  `sum { float }` 268,250 times per iteration. In the interpreter that is +350 instructions per
  call at 3 elements with A (about 94M per iteration), +800 with B. Under a JIT the hand-over at
  the first Float leaves a 9 to 11% gain at 3 elements (the first block call is inlined) and 1%
  at 30.
- **Blockless `sum` of 1,000 elements is 6 to 7% cheaper in A and B**, in every mode, and
  unchanged in `with_jit`: `rb_ary_sum` is now reached through the `ary_sum` primitive, and the
  compiler lays out the always-inlined loop differently. Not investigated.

### ZJIT: plain Ruby `+` against the per-element primitive (`always/hir.sh`, `always/out/hir-*.txt`)

`--zjit-dump-hir` on `a.sum { |x| x }` (variant B, the loop):

```
v152:BasicObject = InvokeBlockIseqDirect (...), v151, v143
PatchPoint MethodRedefined(#<Class:Integer>@..., ===@..., cme:...)
v233:BoolExact = IsA v152, v159
CondBranchTest v233, bb18(), bb11()
bb18():
  PatchPoint MethodRedefined(Integer@..., +@..., cme:...)
  v237:Fixnum = GuardType v152, Fixnum recompile
  v238:Fixnum = FixnumAdd v110, v237
```

Variant A at the same point spills five locals (`StoreField` x5) and makes a C call per element:
`InvokeBuiltin ary_sum_fixnum_add, v21, v118, v162`. So yes: with `Integer === value` and
`total += value`, ZJIT emits `IsA` + `GuardType` + `FixnumAdd` itself, the `Integer === init`
test folds away, and the loop keeps no stores. That is the −74% against −65% above. The cost
moves to the interpreter (`Integer ===` is a method call there: +67% per element) and to YJIT
(−49% against −53%). Semantics: B calls a redefined `Integer#+` for Integer block values
(`[1, 1].sum { _1 }` gives 202 under a test redefinition; C and A give 2). C never calls
`Integer#+` for Integer elements, whatever the init (`init_is_a_value` is reached only for an
init that is not Integer, Rational or Float, or after a non-numeric element), so the review's
premise there doesn't hold; the documentation does allow it ("may not respect method
redefinition of "+" methods such as Integer#+"). `Integer` and `===` are also resolved as
constants and a method call, which C never does.

Compile cost, `hir.rb` (one call site per form, call threshold 2):

| Call site | stock | `with_jit` | A | B | C (count only) |
|---|---|---|---|---|---|
| `a.sum`: HIR instructions / code bytes | 14 / 488 | 30 / 596 | 28 / 592 | 26 / 584 | 14 / 488 |
| `a.sum { }` | 14 / 516 | 86 / 1,996 | 80 / 1,968 | 61 / 1,768 | 14 / 516 |
| `a.count` | 14 / 488 | 26 / 580 | 26 / 580 | 26 / 580 | 26 / 580 |
| `a.count { }` | 14 / 516 | 43 / 1,184 | 43 / 1,184 | 43 / 1,184 | 43 / 1,184 |
| `a.count(2)` | 15 / 496 | 26 / 584 | 26 / 584 | 26 / 584 | 26 / 584 |
| side-exit bytes, whole script (`--zjit-stats`) | 1,644 | 4,588 | 4,420 | 3,740 | |

Blockless `sum` in A/B is `PushInlineFrame`, four or five `StoreField`s (the method's locals,
spilled because `InvokeBuiltin` isn't leaf), `InvokeBuiltin ary_sum`, `PopInlineFrame`, in place of
one `CCallVariadic`: +100 bytes per call site. Blockless `count` is the same shape with the
`<inline_expr>` builtin. A leaf annotation for the length `cexpr`, or a ZJIT-inlined
`rb_builtin_ary_length`, would remove the spills; not tried. Compile times from `--zjit-stats`
aren't reported: they are wall clock on a loaded machine.

### Reflection and tracing (`always/probe.rb`, same output under interpreter, YJIT, ZJIT unless noted)

| | stock | `with_jit` (interp / JIT) | unconditional (A, B, C) |
|---|---|---|---|
| `count`/`sum` `Method#parameters` | `[[:rest]]` | `[[:rest]]` / `[[:opt, :obj]]`, `[[:opt, :init]]` | `[[:opt, :obj]]`, `[[:opt, :init]]` (C: `sum` stays `[[:rest]]`) |
| `source_location` | `nil` | `nil` / `<internal:array>` | `<internal:array>` in every mode |
| TracePoint | `c_call`/`c_return` | `c_call` / `call` (`:c_trace` doesn't change it here) | `call`/`return` in every mode |
| `owner`, arity | `Array`, −1 | same | same |
| Backtrace from the block, `caller_locations` | `Array#sum@file:line` | same | same (Bug #20968 already hides the frame) |
| `count(1) { }` warning | `file:line` | `file:line` (helper) | `<internal:array>:286` with plain `rb_warn`; `file:line` with the `rb_source_location` change |

So unconditional definitions remove the mode dependence; what remains is the same difference
`each_index` already has from a C method (`:call` events, `<internal:array>` source location,
named optional parameter).

### The warning location: remove `rb_ec_caller_source_location`

Options for the line of `count(obj) { }`'s "given block not used":

1. **Make `rb_source_location` skip `<internal:` frames** (recommended; commit `e309b74` in
   `count-always`, `always/rb_source_location-skip-internal.diff`). Ruby 4.0 already shows a
   builtin Ruby method at its caller's line in backtraces [Bug #20968]; this applies the same
   rule to the `file:line:` prefix of `rb_warn` and the other `rb_source_location` users
   (constant and autoload locations, `eval`'s default file name, `Dir.chdir`'s conflict warning).
   20 lines in `vm.c`, no new API, falls back to the innermost frame when all are internal (boot).
   The primitive is then plain `rb_warn`. It fixes any future warning from a builtin Ruby method,
   not only this one. Checked: the right line from a top-level call, from inside a Ruby
   `Array#each` block under ZJIT (two internal frames to skip) and after 1,000 JIT-compiled calls
   (`always/warnjit.rb`); `test_module`, `test_autoload`, `test_eval`, `test_exception`,
   `test_rubyoptions`, `test_dir`, `test_const`, `test_method`, `test_settracefunc` pass in all
   three modes with it.
2. Accept `<internal:array>:286: warning: given block not used`. No code, but it contradicts
   #20968 and is a visible regression from C.
3. Keep the helper. Works, but a new exported function in `vm_backtrace.c` for one warning.
4. `warn("given block not used", uplevel: ...)` from Ruby: dispatches the overridable private
   `Kernel#warn` on the array (a subclass's `warn` would be called), and `rb_warn_m` calls
   `Location#path`/`#lineno` through `rb_funcall`. Rejected.

No existing API returns a frame's path and line without that dispatch: `rb_ec_backtrace_location_ary`
returns Location objects, and `location_path`/`location_lineno` are static.

### Tests and differentials

`always/run_tests.sh` (the lane's runner, files widened to the `rb_source_location` users):
`test_array`, `test_enum`, `test_enumerator`, `test_iterator`, `test_backtrace`, `test_yjit`,
`test_zjit_cli`, `test_module`, `test_autoload`, `test_eval`, `test_exception`, `test_rubyoptions`,
`test_dir`, `test_const`, `test_method`, `test_settracefunc`; then `btest`. Logs:
`always/out/tests-c.log`, `tests-b.log`.

| Build | interpreter | `--yjit` | `--zjit` | `btest` interp / ZJIT / YJIT |
|---|---|---|---|---|
| C (count only, proposed) | 1,705 tests, 46,744 assertions, 0 F, 0 E | 1,708, 0 F, 0 E | 1,705, 0 F, 0 E | PASS 2,162 / 2,162 / 2,159 |
| B (count + plain-Ruby sum, with the `vm.c` change) | 1,711, 47,344, 0 F, 0 E | 1,714, 0 F, 0 E | 1,711, 0 F, 0 E | PASS 2,162 / 2,162 / 2,159 |

- `make zjit-test` wasn't needed for C: no ZJIT HIR snapshot calls `Array#count` (the one
  `.count` in `opt_tests.rs` is an `attr_reader` on a test class), and C leaves `sum` in C, so the
  two snapshots patch 2 rewrote go back to master's `CCallVariadic`. A and B would need them
  regenerated again (different locals); not done, since `sum` isn't proposed.
- `always/diff_sum.rb`: 850 arrays (Floats heavy on ±0.0, ±inf, NaN, subnormals, `Float::MAX`;
  mixed Integer, Bignum, Rational, Complex and Float; Fixnum sums crossing `2**62`) times 10 inits
  (none, 0, 10, `2**64`, 0.0, −0.0, 1.5, NaN, `1/3r`, `1i`), blockless, identity block and a
  block that returns Integers as Integers, plus three `count` forms; every Float printed as its
  64-bit pattern. Output (9,350 lines) is byte-identical to stock master in all three modes on A,
  B and C, so Kahan-Babuska compensation and the hand-over are bit-exact.
- `always/probe.rb`, `always/warnjit.rb`: outputs quoted in the tables above.

### Recommendation

- **Propose `count` alone, unconditional, as patch 2: `patches/ruby/2-array-count-in-ruby.unconditional.patch`**
  (two commits: the `rb_source_location` change, then `count`; applies on 8b26712bad after patch 1
  and on upstream 8c579c076a). It follows `each_index` exactly, deletes `rb_ary_count`, keeps no
  mode-dependent behaviour, needs no ZJIT snapshot change and no `vm_backtrace.c` helper. Its
  interpreter cost is real per call (+127 instructions for blockless `count`, +240 at one element
  with a block, about +4% at 10, +1% at 1,000) but small for the callers we traced, and the JITs
  gain on every form except `count(obj)` (+3 to +10%). Wall-clock `--headline` interpreter runs
  are still needed before sending, as #19627 and #19501 did; we didn't run them.
- **The interpreter cost is not within noise**, so by the rule set for this task patch 2 was not
  replaced: `2-array-count-sum-in-ruby.patch` is unchanged and the count-only patch sits beside
  it. Rename it into place once the headline runs agree.
- **Hold `sum`.** Unconditional costs the interpreter 18 to 39% per call (A) or 65% per element
  (B), and the largest real caller (hexapdf, Floats) gains 9 to 11% under a JIT. If it is
  proposed later, keep it under `with_jit` or wait for a cheaper interpreter path. For the JIT
  loop, B's plain `Integer === value` / `total += value` gives ZJIT the better code (−74%, no
  per-element C call); a ZJIT-annotated `Primitive.rb_builtin_fixnum_p` (lowered to a type test
  like `rb_builtin_fixnum_inc`) would keep that without the interpreter's `===` call.

## Patch 1 alone: tests and wall clock (December 22, 2026, late evening)

Until now patch 1 (`Array#<=>`) was tested only stacked with the `count`/`sum` patch. Built
alone this time: worktree `src/ruby-p1-alone` (branch `p1-alone`, 94bfd35 on 8b26712bad, the
commit in `patches/ruby/1-array-cmp-fastpath.patch`), `-O3` with the configure line of
`ruby-master-fresh` (`research/patch-bench/build.sh`), installed as `opt/ruby-master-p1-arycmp`.

Tests (`research/patch-bench/out/tests-p1.log`, `p1-correctness.txt`):

- `verify/diff_iterators.rb` (3,000 generated arrays, 39,006 lines) and `verify/diff_array_cmp.rb`
  (1,232 lines): byte-identical to `ruby-master-fresh` in the interpreter, `--yjit`, `--zjit` and
  both JITs at call threshold 2 (`research/patch-bench/diff.sh`).
- `test_array`, `test_enum`, `test_backtrace`: 657 tests, 29,848 assertions, 0 failures, 0 errors,
  in all three modes. `btest`: PASS 2,162 (interpreter, ZJIT), 2,159 (YJIT).

Wall clock (`research/patch-bench/time_p1.sh`, outputs `research/patch-bench/out/time-p1-{interp,yjit,zjit}.md`
with the raw values and `uptime` per run): benchmark-driver 0.17.0, ips runner, run-duration 1 s,
5 runs per mode, median i/s; each run started after the 1-minute load stayed under 3 for three
checks 30 s apart. Load at the starts 1.2 to 4.1 (the gate passes on the average, so a start can
read above 3). macOS arm64, M2 Pro, both `-O3`.

| benchmark | interp | YJIT | ZJIT |
|---|---:|---:|---:|
| `int` | 6.88x | 6.87x | 6.73x |
| `string` | 6.55x | 6.41x | 6.44x |
| `float` | 6.81x | 6.91x | 6.87x |
| `symbol` (`[:a, 1] <=> [:a, 2]`) | 1.09x | 1.09x | 1.10x |
| `long_int` | 9.05x | 9.19x | 9.02x |
| `sort_by_pair` | 3.55x | 3.63x | 3.69x |
| GitLab `sort_by { sortable_name }` | 1.41x | 1.54x | 1.47x |
| GitLab presplit `sort` | 3.36x | 3.29x | 3.30x |
| Discourse reactions | 1.82x | 1.96x | 2.11x |
| Forem categories | 1.34x | 1.38x | 1.48x |
| ServerTiming | 2.96x | 3.11x | 3.22x |
| ActionView rank | 2.66x | 3.37x | 5.79x |

- `int` is 82 ns to 12 ns per comparison (interpreter), a bigger ratio than the instruction
  counts (1,922 to 363): the guard's hash insert/delete and setjmp cost more per instruction.
- `symbol` gains 9% because the Integer pair after the Symbol pair skips its method call inside
  the guard. The `[:a] <=> [:b]` case with nothing to skip has no benchmark row.
- These ratios are filled into `patches/ruby/1-array-cmp-fastpath.pr.md`.

## `count` alone (patch 2, unconditional): tests and wall clock (December 23, 2026)

Built alone: worktree `src/ruby-count-alone` (branch `count-alone`, the two commits of
`patches/ruby/2-array-count-in-ruby.unconditional.patch` on plain 8b26712bad), `-O3`, installed as
`opt/ruby-master-count-alone`. The patch now applies on 8b26712bad, on 8b26712bad + patch 1 and
on 8c579c076a (`git apply --check`), and was regenerated from this branch.

**`benchmark/array_count.yml` had `loop_count: 2000`.** With a fixed 2,000 iterations the
measurement for `[1, 2, 3].count` lasts about 20 µs, so it timed ZJIT compiling `count` and process
noise (first run: ZJIT 0.06x, YJIT 0.19x). The line is removed from the patch, so benchmark-driver
calibrates the loop; the rows below are from the rerun.

Tests (`research/patch-bench/out/tests-count.log`): the 16 files of `always/run_tests.sh`: 1,687
tests (1,690 under `--yjit`), 0 failures, 0 errors, 6 skips, in all three modes; `btest` PASS.
`always/diff_sum.rb` (9,350 lines) and `verify/diff_iterators.rb` (39,006 lines) byte-identical to
`ruby-master-fresh` in five modes (`research/patch-bench/diff.sh`).

Wall clock (`research/patch-bench/time_count2.sh` for `array_count.yml`, `time_rest.sh` for the
real callers; `out/time-count2-*.md`, `out/time-count-*.md`), 5 runs, medians, load at the starts
1.2 to 4.3:

| | interp | YJIT | ZJIT |
|---|---:|---:|---:|
| `orders.count { o[:paid] }`, 3,000 | 0.60x | 0.91x | 2.32x |
| `[1, 2, 3].count { x > 1 }` | 0.48x | 0.87x | 2.85x |
| `ints.count(7)` | 1.00x | 1.00x | 0.98x |
| `[1, 2, 3].count` | 0.50x | 1.00x | 0.97x |
| ActionView `count > 1` (real callers) | 0.68x | 1.11x | 1.52x |
| `Journey::Route#score` | 0.86x | 1.12x | 1.26x |
| Discourse `count { pending? }` | 0.54x | 1.64x | 2.79x |

- **The instruction estimates understated the interpreter cost.** They put `count { }` at +1%
  per element at 1,000 elements; wall clock says a 3,000-element `count` with an empty block is
  68 to 80 µs (+17%), and 77 to 134 µs with `o[:paid]` (direct timing loop, two runs each,
  `research/patch-bench/count_block_timing.rb`). Blockless `count` is 10 to 20 ns per call.
- `array_count.yml` calls `count` from benchmark-driver's top-level loop, which no JIT compiles, so
  its YJIT column is interpreted caller to compiled `count`: the block forms lose 9 to 13% there.
  The real-caller shapes run inside a block that both JITs compile, and there YJIT gains 11 to
  64%, ZJIT 26 to 179%.
- So patch 2 as proposed trades a real interpreter slowdown on every `count` form except
  `count(obj)` for JIT gains. The PR text now says this and asks whether `with_jit` is preferred.
  The `--headline` placeholder stays open.

### railsbench, master vs `count` alone (December 23, 2026, morning)

`research/patch-bench/headline_count.sh`: ruby-bench ad736c2 `railsbench` run directly with its
default harness (not `run_benchmarks.rb --headline`), 10 warm-up + 20 measured iterations per
process, 3 processes per build and mode, builds alternated, each after the quiet gate; gems in
`opt/gems-8b26712bad`. Outputs `research/patch-bench/out/headline-count.txt` and `out/headline-count/`.

| mean ms per iteration (3 processes) | interp | YJIT | ZJIT |
|---|---|---|---|
| master `ruby-master-fresh` | 906, 939, 917 | 473, 476, 495 | 446, 444, 478 |
| `ruby-master-count-alone` | 914, 904, 907 | 474, 478, 491 | 453, 453, 472 |

Medians 917 vs 907, 476 vs 478, 446 vs 453: inside the per-build spread, so no measurable change.
That fits the estimate (12,078 blockless calls at +10 ns is 0.12 ms of a 900 ms iteration).
erubi-rails, lobsters and shipit were not run; that placeholder stays.

### Patch 1 and patches 1+2 on -O3 builds, ZJIT (December 23, 2026, afternoon)

`bench/run_candidates.py`, rounds `p12-o3-1` and `p12-o3-2` in `results/candidates-2026-12-22.json`
(load 2.7 to 3.6). `ruby-master-fresh` is -O3 master 8b26712bad; `ruby-master-p1-arycmp` adds
patch 1 (`Array#<=>`) only; `ruby-master-count-always` adds patches 1 and 2. ms per iteration,
round 1 / round 2:

| | master | patch 1 | patches 1+2 |
|---|---|---|---|
| published code | 238.8 / 242.4 | 194.0 / 199.0 | 169.2 / 170.9 |
| `report_aggregate_topn` | 162.0 / 162.8 | 147.9 / 151.0 | 147.7 / 149.0 |
| `report_aggregate_data` | 166.6 / 167.7 | 122.6 / 122.8 | 122.3 / 127.0 |

Python in the same rounds: `python-tc` 165.0 / 171.9, slots dataclass (`py-dataclass-tc`)
119.6 / 121.5. Patch 1 alone takes 18% off the published code and still trails Python; patch 2
was set aside on December 23 (`archive/README.md`), so the published claim uses patch 1 only.
The idiomatic-code revision of December 23 left ReportAggregate unchanged on both sides, so these
rounds still describe the published code.
