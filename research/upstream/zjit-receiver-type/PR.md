ZJIT: Use static receiver class for skewed megamorphic profiles

`resolve_receiver_type` falls back to the statically known receiver class when the profile is `NoProfile`, `Polymorphic` or `Megamorphic`. It doesn't for `SkewedMegamorphic`. `type_specialize` then gives up with `SendMegamorphic`, even when the class is known.

I hit this with inlined methods. A callee's profile is shared by all its callers, so it can be megamorphic while the caller knows the exact class. #18565 handled that for megamorphic profiles and #19162 for polymorphic ones. A skewed megamorphic profile is the same case. Today it gets worse code than a plain megamorphic one.

It's easy to get a skewed profile. Since #19540, a receiver with a singleton class is counted as "other". So 4 samples of one class plus 1 `extend`ed object is skewed megamorphic.

Repro with default flags:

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

`ruby --zjit --zjit-stats-quiet`:

```
before: {dynamic_send_count: 1000000, send_fallback_send_megamorphic: 1000000}
after:  {dynamic_send_count: 0, send_fallback_send_megamorphic: 0}
```

Before, the inlined `len` keeps `Send v109, :length # SendFallbackReason: Send: megamorphic call site` with `v109:ArrayExact`. After, it is `ArrayLength`. With 2 Arrays and 3 singleton objects (plain megamorphic), master already compiles `ArrayLength`.

The same happens to `BasicObject#!=` from #19162, whose `==` profile is shared by every caller. The new test is a copy of `opt_neq_object_with_polymorphic_eq_profile` with a skewed megamorphic `==` profile: 10 Symbols, 2 Objects and 1 object with a singleton class. Without the change it compiles `Send v16, :==, v10 # SendFallbackReason: Send: megamorphic call site`. With it, `IsBitEqual`.

Instructions retired for the whole process, 3 runs each: the script above goes from about 530M to 310M, and a `!=` version of it from about 815M to 584M.

On my own web benchmarks nothing changes, because none of them builds this profile shape. I only saw it there on an older master, with a Ruby `Array#each_with_index` loaded on top.

#18616 rewrites the code around this match but keeps `resolve_receiver_type` as is, so the two shouldn't conflict beyond the test file.
