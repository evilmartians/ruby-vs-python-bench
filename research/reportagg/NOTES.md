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
