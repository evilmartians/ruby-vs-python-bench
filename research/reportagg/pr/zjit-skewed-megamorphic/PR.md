# ZJIT: Use the static receiver type when the profile is skewed megamorphic

Branch: `zjit-skewed-megamorphic-static-type` in `src/ruby-proposed` (on master 8b26712bad).
Patch: `research/reportagg/pr/zjit-skewed-megamorphic/0001-*.patch`. Not pushed, not filed.
Upstream master (8c579c076a, December 22, 2026) still has the same match arm.

## Title

ZJIT: Use the static receiver type when the profile is skewed megamorphic

## Body

`resolve_receiver_type` falls back to the statically known class when the profile says
`NoProfile`, `Polymorphic` or `Megamorphic`, but not when it says `SkewedMegamorphic`. So a
receiver that HIR already knows is `ArrayExact` still becomes a dynamic `Send` with
`SendFallbackReason: megamorphic call site` whenever its profile saw more than eight types with one
of them at 75% or more.

I hit this with inlining. A small method's profile is shared by every caller, so once it's inlined
into a caller that passes an array literal, its `x.length` or `self[i]` keeps the polluted profile
even though the receiver type is known right there. I saw it with a Ruby definition of
`each_with_index` inlined into a loop: the inlined `length` and `[]` stayed megamorphic sends,
1.41 million of them in my run, two per iteration. With this one-line change they become
`ArrayLength` / `ArrayAref`, dynamic sends drop from 1,412,995 to 725, and `break` out of the block
becomes a jump (29 throws instead of 27,960).

`SkewedMegamorphic` doesn't do anything with its `profiled_type` at the call sites that go through
`resolve_receiver_type` today (the doc comment says "may be optimized in the future, but for now we
don't"), so treating it like `Megamorphic` here only adds the static fallback. When there's no
static type it returns the profile result unchanged, as before.

A related gap I didn't touch: `single_class_ignoring_slot_size` folds slot-size variants of one
class only for polymorphic profiles, so an Array method called on arrays of many sizes can count as
megamorphic when it's really one class.

### Tests

`test_inlined_skewed_megamorphic_receiver_uses_static_type` in `zjit/src/hir/opt_tests.rs`: `len(x) =
x.length` is profiled with arrays plus nine other receiver classes, then inlined into a method that
passes an array literal. Without the fix the inlined call is
`Send v12, :length # SendFallbackReason: Send: megamorphic call site`; with it, it's `ArrayLength`.
I ran it both ways, and the 101 existing ZJIT tests whose names mention polymorphic, megamorphic or
receiver still pass (each in its own process, the way nextest runs them).

### Benchmark

`research/reportagg/bench/zjit_skewed_megamorphic.rb`: `len(x) = x.length` called with ten
receiver classes, mostly arrays, then inlined into a loop that passes an array literal. It prints
`dynamic_send_count` and `send_fallback_send_megamorphic` under `--zjit-stats`. Not run on a quiet
machine; no timing claims.
