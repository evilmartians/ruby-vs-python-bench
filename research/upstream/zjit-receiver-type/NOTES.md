# ZJIT: a statically known receiver class loses to a skewed megamorphic profile

Checked from scratch on December 22, 2026.

## Verdict

The code claim holds. The Router numbers don't carry over.

- `Function::resolve_receiver_type` (`zjit/src/hir.rs`) uses the receiver's statically known class only when the profile is `NoProfile`, `Polymorphic` or `Megamorphic`. For `SkewedMegamorphic` it returns the profile result, and `type_specialize` then emits a dynamic `Send` with reason `SendMegamorphic`, even when the receiver is `ArrayExact` or `ObjectExact`. This is the same in `src/ruby-fresh` (8b26712bad) and in current upstream master (8c579c076a, December 22, 20:30 UTC). Nobody has changed or fixed it.
- It happens with default ZJIT flags. No `--zjit-inline-threshold` needed. Two repros below, one of them through the stock `BasicObject#!=` that ZJIT defines in Ruby.
- The one-line patch fixes both repros: 1,000,000 dynamic sends to 0, and instructions retired drop by 45% and 28%.
- Router: the 1,412,995 dynamic sends were real, but only on master 3732ab9a9f with `research/jit/jit_prelude.rb` and `--zjit-inline-threshold=200`. On 8b26712bad with the same prelude and flags there are no megamorphic sends at all (788 to 9,022 dynamic sends, none of them `send_megamorphic`), and on 8c579c076a there are 0 dynamic sends. Stock Router and both `router_*` variants never hit this, on any build, in any of the four configurations I ran. The patch changes no Router counter on current master.

So: a real missed optimization, worth a small upstream PR, but it does nothing for our Router numbers on the builds we now measure.

## Why the code prefers the profile

`git log -L` on `resolve_receiver_type` in a clone of ruby/ruby (history since March 2025):

| commit | date | change |
|---|---|---|
| 6902bc71b | 2025-11-01 | Stan Lo: refactor; the static class always wins |
| d05f23b51 | 2025-11-06 | Stan Lo: adds `Megamorphic`/`SkewedMegamorphic` results (#15032) |
| cd28a282c | 2026-05-20 | Max Bernstein: prefer profile over static type, static class only for `NoProfile`. Reason: "Profile data carries shape information that the static type lacks" |
| f25d7719e | 2026-08-30 | Max Bernstein: also for `Megamorphic` (#18565): "we might know the class statically ... due to inlining" |
| 81c5830a6 | 2026-10-15 | Nozomi Hijikata: also for `Polymorphic` (#19162, `BasicObject#!=` hook). The PR text names this exact problem: the `==` profile inside `!=` is shared by all callers |

`SkewedMegamorphic` was never added. Nothing in the history says it was left out on purpose. The only comment is on `resolve_receiver_type_from_profile`: "SkewedMegamorphic may be optimized in the future, but for now we don't", which describes the profile path. Preferring the profile still makes sense for `Monomorphic` and `SkewedPolymorphic`, because those carry a shape the specializer uses. For `SkewedMegamorphic` the caller throws the profile away anyway, so falling back to the static class loses nothing.

## How a profile gets skewed megamorphic

`DistributionSummary::new` (`zjit/src/distribution.rs`): more than 8 distinct types, or any `other` count, makes a profile megamorphic; if the top type is 75% or more of the samples, it is `SkewedMegamorphic`.

Two things make that common with only 5 profiles per instruction:

1. Since ruby/ruby#19540 (merged October 28, 2026), a receiver whose class is the singleton class of a non-Module object is recorded as `other` (`observe_profiled_type` in `profile.rs`). So 4 Arrays plus 1 `extend`ed or `def obj.x` object is `SkewedMegamorphic`. Shopify/ruby#1099 found singleton-object receivers are 50 to 69% of `send_megamorphic` across nine Rails apps (Rails' logger is one).
2. Inlining a method calls `reset_profiles_remaining` on the callee (`hir.rs`, `AddIseqMode::Inlined`), so a widely inlined method keeps collecting samples from every caller. That's how the prelude's `Array#each_with_index` piled up many array shapes on 3732ab9a9f.

A static class that disagrees with a shared profile needs a caller that knows more than the callee's profile: an inlined callee, as in both repros.

## Repros

`repro.rb`: a user method `len(x) = x.length`, profiled with 4 Arrays and 1 singleton String, inlined into `hot(a)` after `a.empty?` guards `a` as `ArrayExact`. Modes `skewed`, `mega` (2 Arrays, 3 singleton objects) and `clean`. `repro_neq.rb`: the `==` inside ZJIT's Ruby `BasicObject#!=`, profiled with Symbols and one singleton object, inlined into `NULL != value` where `NULL` is a constant `Object` (`ObjectExact`). Run with `--disable-gems` so RubyGems doesn't touch the `!=` profile first.

The HIR (`--zjit-dump-hir`), unpatched:

```
repro.rb skewed:   v139:BasicObject = Send v109, :length # SendFallbackReason: Send: megamorphic call site   (v109:ArrayExact)
repro.rb mega:     v153:CInt64 = ArrayLength v109
repro_neq skewed:  v41:BasicObject = Send v16, :==, v10 # SendFallbackReason: Send: megamorphic call site   (v16:ObjectExact)
```

A plain megamorphic profile already gets the fast path. The skewed one, which is more predictable, gets the slow one.

Counters (`--zjit --zjit-stats-quiet`, default flags, 1,000,000 calls measured after warmup; `out/repro-counters.txt`):

| repro | build | dynamic sends | send_megamorphic | side exits |
|---|---|---:|---:|---:|
| repro.rb skewed | unpatched 8c579c076a | 1,000,000 | 1,000,000 | 0 |
| repro.rb skewed | patched | 0 | 0 | 0 |
| repro.rb mega, clean | both | 0 | 0 | 0 |
| repro_neq.rb skewed | unpatched | 1,000,000 | 1,000,000 | 0 |
| repro_neq.rb skewed | patched | 0 | 0 | 0 |
| repro_neq.rb mega | both | 0 | 0 | 0 |

Same counts on 8b26712bad (`src/ruby-fresh`) unpatched. Instructions retired (`/usr/bin/time -l`, whole process, 3 runs each, `out/repro-insns.txt`):

| repro | unpatched | patched |
|---|---:|---:|
| repro.rb skewed | 492M to 519M | 269M to 270M |
| repro_neq.rb skewed | 813M to 816M | 581M to 587M |

No dynamic send ever side-exits, so nothing recompiles the method later: the slow path is permanent. A wrong-class `Monomorphic` profile, by contrast, fails its guard, recompiles and heals (I checked: 0 dynamic sends, 0 exits after warmup).

## Router

`router_counters.sh unpatched|patched [variant]`, 10 iterations of `harness.rb Router`, checksum 3339975284 everywhere. Configs: default; `--zjit-inline-threshold=200`; `-r research/jit/jit_prelude.rb`; both. Current master (8c579c076a), dynamic sends / side exits:

| workload | default | it200 | prelude | prelude + it200 |
|---|---|---|---|---|
| Router, unpatched | 9,000 / 9,291 | 9,000 / 9,291 | 234,599 / 9,291 | 0 / 0 |
| Router, patched | 9,000 / 9,291 | 9,000 / 9,291 | 234,599 / 9,291 | 0 / 0 |
| router_find, router_match_p | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 |

Identical counters, so the patch doesn't touch Router. The 9,291 exits are `exception_handler` (the `break` out of `each_with_index`), not this. Instruction counts differ by up to 5% between builds and runs here with identical counters, which is noise on a machine at load 20 to 50.

`prelude + it200` on other builds, for the earlier claim:

| build | dynamic sends | send_megamorphic |
|---|---:|---:|
| opt/ruby-master, 3732ab9a9f | 478,902 | 469,876 |
| research/jit/build/zjitfix-ruby (3732ab9a9f + patch) | 788 | 5 |
| opt/ruby-master-fresh, 8b26712bad, installed | 9,022 | 0 |
| src/ruby-fresh, 8b26712bad, build tree | 782 | 5 |
| 8c579c076a, unpatched | 0 | 0 |

Both are deterministic across reruns. The earlier 1,412,995 is the first row measured with a different harness and run length (`research/jit/stats.rb`). Between 3732ab9a9f and 8b26712bad there are 13 commits and only one in `zjit/` (Module#name typing), plus a RubyGems 4.1.3 bump, so the skewed profile came from which boot-time code happened to call the prelude's `each_with_index` before it was inlined. The prelude method is not stock Ruby. Stock `Array#each`, `#map`, `#select` and `#find` in `array.rb` use `Primitive` calls, not sends on `self`, so they can't hit this.

## The patch

`zjit-skewed-megamorphic-static-type.patch`, against 8c579c076a:

- `hir.rs`: add `| ReceiverTypeResolution::SkewedMegamorphic { .. }` to the fallback arm.
- `hir/opt_tests.rs`: `opt_neq_object_with_skewed_megamorphic_eq_profile`, a sibling of `opt_neq_object_with_polymorphic_eq_profile` (from #19162). It builds a skewed megamorphic `==` profile in `BasicObject#!=` (10 Symbols, 1 singleton object, 2 `Object`s) and checks that `NULL != value` still folds to `IsBitEqual`.

Tests, on the patched 8c579c076a (logs in `out/`):

- `make zjit-test` (dev build, cargo-nextest): 2464 passed, 1 skipped, 0 failed (`zjit-test-full-patched.log`). Two OOM tests ran over 10 minutes at load 50 but passed.
- The new test fails without the `hir.rs` change: it compiles `v41:BasicObject = Send v16, :==, v10 # SendFallbackReason: Send: megamorphic call site` (`zjit-test-new-test-without-fix.log`). With the change it passes.
- `test/ruby/test_zjit.rb` no longer exists: upstream moved those tests into the Rust harness and renamed the rest `test/ruby/test_zjit_cli.rb` (3beab8662, July 2026). `test_zjit_cli.rb`: 35 tests, 7897 assertions, 0 failures (`test-zjit-cli-patched.log`).
- `btest` with `--zjit` and with `--zjit-call-threshold=1`: PASS all 2163 tests, both (`btest-zjit*-patched.log`, run with `RUBY_TEST_TIMEOUT_SCALE=4`). A first `make btest RUN_OPTS=--zjit` without the scale had 1 failure: `test_yjit_30k_ifelse.rb` hit the 180 s timeout at load 50. It passed with the longer timeout.

Timing: the benchmark rerun had ended by 13:12, but other jobs kept the load at 20 to 60 all afternoon, so I did no wall-clock timing. Everything here is counters and instructions retired, all at background priority.

## Related upstream work

- No open PR or issue on ruby/ruby or Shopify/ruby mentions skewed megamorphic profiles with static types. Searched: "SkewedMegamorphic", "skewed megamorphic", "resolve_receiver_type", ZJIT megamorphic issues.
- ruby/ruby#18616 (Max Bernstein, "Seed polymorphic type branches with shape data too", open, approved, last updated December 16) rewrites `type_specialize` around the same match but keeps `resolve_receiver_type` as is, and still routes `SkewedMegamorphic` to `SendMegamorphic`. My patch touches only `resolve_receiver_type`'s body, so it should rebase cleanly over it; the test file may need a trivial merge.
- #18565 and #19162 are the precedents; the PR draft cites them.

## Builds and files

- `src/ruby-upstream-2026-12-22`: clone of ruby/ruby master since March 2025, at 8c579c076a.
- `src/ruby-zjit-receiver-type`: git worktree of it, local branch `zjit-skewed-megamorphic-static-type`, patch applied (not committed, not pushed).
- `src/ruby-zjit-receiver-type-build-rel`: release build. `ruby-unpatched` is the binary from before the patch; `run-unpatched`, `run-patched` and `*-stub` wrappers run from the build tree. `ext/openssl` does not build here (it picks up OpenSSL 4.1 headers from Homebrew), so the `-stub` wrappers put an empty `openssl.rb` (`src/ruby-zjit-receiver-type-stubs`) and the bundled `base64` on the load path. Router never calls OpenSSL.
- `src/ruby-zjit-receiver-type-build-dev`: `--enable-zjit=dev` build for `make zjit-test`. Homebrew's `cargo` is broken on this machine (libgit2 wants libllhttp 9.4, 9.5 is installed); I ran it through a wrapper that points `DYLD_FALLBACK_LIBRARY_PATH` at a symlink, and a downloaded `cargo-nextest`, both in the session scratchpad. Nothing system-wide was changed.
- `pr_snippet.rb`: the shorter form of `repro.rb` used in `PR.md` (unpatched 1,000,000 dynamic sends and about 530M instructions, patched 0 and about 310M).
- `out/`: stats, time output, counter tables and test logs.

## ruby-bench counters, stock vs patched 8c579c076a (December 23, 2026)

Full installs this time, so the Rails benchmarks can load OpenSSL: `opt/ruby-8c579c076a` (clean
`src/ruby-upstream-2026-12-22`) and `opt/ruby-8c579c076a-zjitfix` (`src/ruby-zjit-receiver-type`,
whose diff is byte-identical to `patches/ruby/3-...on-8c579c076a.patch`), both `-O3` with the
configure line of `ruby-master-fresh` (`research/patch-bench/build2.sh`). `pr_snippet.rb` on them:
1,000,000 and 0 dynamic sends, as before. Gems in `opt/gems-8c579c076a`, shared by both.

`research/patch-bench/zjit_counters.sh`: ruby-bench ad736c2 (`research/real-callers/ruby-bench`),
`--zjit --zjit-stats`, `ZJIT_BENCH_STATS=send_fallback_send_megamorphic,dynamic_send_count`,
10 warm-up + 10 iterations, background priority. Counts, not timing (no gate); outputs
`research/patch-bench/out/zjit-{lobsters,railsbench,shipit}-*.txt`.

| per iteration (20th) | send_megamorphic stock | patched | dynamic_send stock | patched |
|---|---:|---:|---:|---:|
| lobsters | 99,548 | 99,548 | 560,574 | 560,574 |
| railsbench | 189,766 | 189,766 | 716,554 | 716,554 |
| shipit | 135,122 | 135,122 | 1,323,335 | 1,323,320 |

Identical in every iteration (first iterations too), and the exit totals of
`send_megamorphic` match (lobsters 2,025,580; railsbench 3,795,818; shipit 2,719,907 vs 2,719,904).
The only differences in the full stats are a few dozen in unrelated counters (compiled iseqs
6,120 vs 6,118 on lobsters). So the patch fixes the repro and nothing in these three apps.
Filled into `patches/ruby/3-zjit-skewed-megamorphic-static-type.pr.md`; the `--headline` timing
placeholder stays open (with identical counters there is nothing for it to show).
