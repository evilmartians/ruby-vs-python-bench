# ZJIT: Use the static receiver type when the profile is skewed megamorphic

Draft, not filed. Branch `proposed-core` in `src/ruby-proposed` (on master 8b26712bad), commit 3 of 3.
It doesn't depend on the other two commits and applies to master on its own.
Patch: `0003-ZJIT-Use-the-static-receiver-type-when-the-profile-i.patch` in this folder.
Microbenchmark: `research/reportagg/bench/zjit_skewed_megamorphic.rb` (prints the dynamic send
counters under `--zjit-stats`); there is no `benchmark/*.yml` for it, since the effect is on
compiled HIR rather than on one Ruby method.

Same change as `pr/zjit-skewed-megamorphic`, plus the two doc comments the review called stale.

## Title

ZJIT: Use the static receiver type when the profile is skewed megamorphic

## Body

`resolve_receiver_type` falls back to the statically known class when the profile says
`NoProfile`, `Polymorphic` or `Megamorphic`, but not when it says `SkewedMegamorphic`. So a
receiver HIR already knows is `ArrayExact` still becomes a dynamic `Send` with
`SendFallbackReason: megamorphic call site` whenever its profile saw more than eight types with one
of them dominant.

I hit this with inlining. A small method's profile is shared by every caller, so once it's inlined
into a caller that passes an array literal, its `x.length` or `self[i]` keeps the polluted profile
even though the receiver type is known right there. With this change those calls become
`ArrayLength` / `ArrayAref`.

`SkewedMegamorphic` didn't do anything with its `profiled_type` at the call sites that go through
`resolve_receiver_type` (the doc comment said it "may be optimized in the future, but for now we
don't"), so treating it like `Megamorphic` here only adds the static fallback. When there's no
static type it returns the profile result unchanged, as before.

The commit also rewrites two doc comments: `resolve_receiver_type`'s said it checks the static
class first and the profile second, which is the reverse of what the code does, and
`resolve_receiver_type_from_profile`'s said SkewedMegamorphic isn't optimized, which is no longer
the whole story.

A related gap I didn't touch: `single_class_ignoring_slot_size` folds slot-size variants of one
class only for polymorphic profiles, so an Array method called on arrays of many sizes can count as
megamorphic when it's really one class.

### Overlap

ruby/ruby#18616 ("Seed polymorphic type branches with shape data too", open, approved) rewrites
`type_specialize` around the same match but keeps `resolve_receiver_type` as is and still routes
`SkewedMegamorphic` to `SendMegamorphic`. This patch changes only `resolve_receiver_type`'s match
arm and the two doc comments, so it should rebase over #18616 with at most a textual merge in
`opt_tests.rs`. If #18616 lands first I'll rebase.

### Tests

`test_inlined_skewed_megamorphic_receiver_uses_static_type` in `zjit/src/hir/opt_tests.rs`:
`len(x) = x.length` is profiled with arrays plus nine other receiver classes, then inlined into a
method that passes an array literal. Without the fix the inlined call is
`Send v12, :length # SendFallbackReason: Send: megamorphic call site`; with it, `ArrayLength`.
`make zjit-test` on the three-commit branch: 2,460 tests run, 2,460 passed, 1 skipped.

### Numbers

On a Router-style workload (`each_with_index` inlined into a loop) the earlier measurement had
dynamic sends drop from 1,412,995 to 725 and `break` become a jump. The merge-ready set has no
Ruby `each_with_index`, so that case is gone from our workloads; we did not build the set without
this commit to measure its share separately. It matters for any inlined method with a polluted
profile.
