# ZJIT: Use the static receiver class for skewed megamorphic profiles

`resolve_receiver_type` falls back to the statically known receiver class when the profile is `NoProfile`, `Polymorphic` or `Megamorphic`. It does not do this for `SkewedMegamorphic`. `type_specialize` then emits a dynamic `Send` with `SendFallbackReason: megamorphic call site`, even when the receiver's type in HIR is `ArrayExact` or `ObjectExact`.

This happens in inlined methods. A callee's profile is shared by all its callers, so it can be megamorphic while the receiver's exact class is known in one caller. #18565 added the static fallback for megamorphic profiles and #19162 for polymorphic ones. A skewed megamorphic profile is the same case. Today it gets worse code than a plain megamorphic profile.

A skewed profile is easy to get. Since #19540, a receiver with a singleton class is profiled as "other". So 4 samples of one class plus 1 object with a singleton method is skewed megamorphic. Shopify/ruby#1099 found that singleton receivers are 50 to 69% of `send_megamorphic` in nine Rails apps.

### Repro on master, default flags

```ruby
def len(x) = x.length

def hot(a, n)
  return 0 if a.empty? # guards a as ArrayExact
  s = 0
  i = 0
  while i < n
    s += len(a)
    i += 1
  end
  s
end

def singleton_string = (+"abc").tap { |s| def s.tag = nil }

25.times { len([1, 2]) }
[[1], [1], [1], [1], singleton_string].each { |x| len(x) }

arr = [1, 2, 3]
40.times { hot(arr, 10) }
RubyVM::ZJIT.reset_stats!
200.times { hot(arr, 5_000) }
p RubyVM::ZJIT.stats.slice(:dynamic_send_count, :send_fallback_send_megamorphic)
```

With `ruby --zjit --zjit-stats-quiet`, master prints 1,000,000 for both counters. With this change both are 0. On master the inlined `len` keeps `Send v109, :length # SendFallbackReason: Send: megamorphic call site` with `v109:ArrayExact`. With this change it is `ArrayLength`. If the profile is plain megamorphic (2 Arrays and 3 singleton objects), master already compiles `ArrayLength`.

A dynamic send never side-exits, so the method is never recompiled and the slow path stays.

### The change

One line: `ReceiverTypeResolution::SkewedMegamorphic { .. }` joins the arm that falls back to the static class. Nothing guards on a skewed megamorphic profile's dominant type today, so the arm loses nothing. Without a static class, the profile result is returned as before. Guarding on the dominant type in that case could be a follow-up.

### Behaviour changes

None visible from Ruby. In compiled code, a skewed megamorphic call site whose receiver class is known statically gets the same specialized code as a megamorphic one, behind the usual `PatchPoint`s.

### Tests

`opt_neq_object_with_skewed_megamorphic_eq_profile` in `zjit/src/hir/opt_tests.rs` is a copy of `opt_neq_object_with_polymorphic_eq_profile` from #19162. The `==` inside `BasicObject#!=` has one profile, shared by every caller. The test fills it with Symbols, one object with a singleton class and two Objects, which makes it skewed megamorphic. Then `NULL != value`, where `NULL` is an Object constant, should still fold to `IsBitEqual`. Without the change it compiles `Send v16, :==, v10 # SendFallbackReason: Send: megamorphic call site`.

`make zjit-test`: 2,464 passed, 1 skipped. `test/ruby/test_zjit_cli.rb` passes. `btest` passes with `--zjit` and with `--zjit-call-threshold=1`.

### Numbers

`--zjit --zjit-stats` on ruby-bench (ad736c2) `lobsters`, `railsbench` and `shipit`, master 8c579c076a with and without this change, 20 iterations each. Counts per iteration once they settle (iteration 20):

| | `send_fallback_send_megamorphic`, master | patched | `dynamic_send_count`, master | patched |
|---|---:|---:|---:|---:|
| `lobsters` | 99,548 | 99,548 | 560,574 | 560,574 |
| `railsbench` | 189,766 | 189,766 | 716,554 | 716,554 |
| `shipit` | 135,122 | 135,122 | 1,323,335 | 1,323,320 |

The change does not move these counters, so the megamorphic sends in these three apps are not the case it handles. It fixes the pattern in the repro, which I have not found in a headline benchmark.

[TO MEASURE: ruby-bench --headline lobsters, railsbench, shipit, master vs patched, ZJIT]

Supplementary: instructions retired for the whole repro process, 3 runs each, drop from about 530M to 310M. A `!=` version of it drops from about 815M to 584M.

### Overlap

#18616 rewrites the code around this match and keeps `resolve_receiver_type` as it is. The two should conflict only in `opt_tests.rs`. I will rebase if #18616 lands first.
