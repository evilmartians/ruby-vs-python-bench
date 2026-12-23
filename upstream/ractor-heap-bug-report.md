Tracker: Bug
Subject: Per-Ractor GC: a Ractor's heap can stay at one page per size class, so it runs ~175x the minor GCs of a thread (2x slower, 3x RSS on macOS)
ruby -v: ruby 4.1.0dev (2026-12-21T19:49:49Z master 8b26712bad) +PRISM [arm64-darwin25]
Backport: (none, master only)

---

## Description

While comparing Ractors with forked processes on web-style workloads, I found one where a Ractor did much worse than a thread: rendering HTML. The script below reduces it. On master, the Ractor takes twice as long as the thread and ends with more than three times the RSS. On Ruby 4.0.5, the two behave the same.

The Ractor's heap never grows. Its 256-byte size class, where the rendered strings go, stays at one page of 255 slots; on the thread it grows to 45 pages. Live objects fill about 190 of those 255 slots, so the Ractor runs a minor GC every 66 allocations, against every 11,600 on the thread.

Each of those minor GCs frees about 66 slots, 26% of the page. A heap grows only when a sweep frees less than 20%, so this one never does.

The output buffer of each render, a 35 KB string, lives for about 390 allocations: six minor GCs, twice the promotion age. So every buffer is promoted before it dies, and old objects keep hitting their limit: 25 majors by `:oldgen` and 8 by `:oldmalloc` in 20,000 renders, against 2 on the thread.

Setting `RUBY_GC_RACTOR_HEAP_INIT_BYTES` to the main heap's default brings the Ractor back to the thread's numbers.

## Reproduction

```ruby
# Usage: ruby ractor_heap_repro.rb thread|ractor [passes] [--why]
# --why also tallies what triggered each GC (checked after every row, so don't time it).
require "erb"
Warning[:experimental] = false

def rows = Array.new(200) { |i| ["Product #{i}", "A fairly long product description, number #{i}, " * 3] }

def row_html(name, desc) = "<tr><td>#{ERB::Util.html_escape(name)}</td><td>#{ERB::Util.html_escape(desc.dup)}</td></tr>"

def render(rows, why = nil)
  buf = +"<table>"
  rows.each do |name, desc|
    buf << row_html(name, desc)
    next unless why
    count = GC.count
    next if count == why[:last]
    info = GC.latest_gc_info
    key = info[:major_by] ? "major_by=#{info[:major_by]}" : "minor gc_by=#{info[:gc_by]}"
    why[:tally][key] += 1
    why[:last] = count
  end
  buf << "</table>"
  buf.bytesize
end

def job(passes, why)
  data = rows
  w = why ? { last: GC.count, tally: Hash.new(0) } : nil
  s0 = GC.stat
  t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  passes.times { render(data, w) }
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0
  s1 = GC.stat
  minors = s1[:minor_gc_count] - s0[:minor_gc_count]
  allocated = s1[:total_allocated_objects] - s0[:total_allocated_objects]
  stats = { seconds: elapsed.round(2), minor_gc: minors, major_gc: s1[:major_gc_count] - s0[:major_gc_count],
            allocations_per_gc: allocated / [s1[:count] - s0[:count], 1].max, heap_pages: s1[:heap_allocated_pages],
            old_objects: s1[:old_objects], oldmalloc_limit_mb: s1[:oldmalloc_increase_bytes_limit] >> 20 }
  stats[:gc_triggers] = w[:tally].sort_by { -_2 }.to_h if w
  stats
end

mode, passes, why = ARGV[0], Integer(ARGV[1] || 20_000), ARGV.include?("--why")
stats = mode == "ractor" ? Ractor.new(passes, why) { |n, y| job(n, y) }.value : Thread.new { job(passes, why) }.value
rss_mb = `ps -o rss= -p #{Process.pid}`.to_i / 1024
puts "#{RUBY_DESCRIPTION}\n#{mode}: #{stats} rss=#{rss_mb}MB"
```

`GC.stat` is read inside the Ractor, because on master its counters are per Ractor. The page and slot counts per size class come from `GC.stat_heap`, read the same way.

## Results

Apple M2 Pro, macOS 26.7, 20,000 passes. Each line ran twice, and the ranges are the two runs; GC counts matched or differed by one. Major GC triggers, where shown, come from one `--why` run.

| | seconds | minor GC | allocations per GC | major GC | heap pages | RSS |
|---|---|---|---|---|---|---|
| master 8b26712bad, thread | 0.98-1.01 | 693 | 11,597 | 2 (`:oldgen`) | 83 | 23 MB |
| master, Ractor | 1.90-1.94 | 121,843 | 66 | 33 (25 `:oldgen`, 8 `:oldmalloc`) | 6 | 74-83 MB |
| master, Ractor, `RUBY_GC_RACTOR_HEAP_INIT_BYTES=2621440` | 0.94-0.96 | 675 | 11,923 | 1 (`:oldgen`) | 51 | 24-25 MB |
| master, Ractor, `RUBY_GC_HEAP_FREE_SLOTS_MIN_RATIO=0.6` | 1.17 | 24,523 | 328 | 1 | 7 | 18 MB |
| 4.0.5, thread | 1.10-1.18 | 779-780 | 10,333 | 1 | 84 | 25-26 MB |
| 4.0.5, Ractor | 1.15-1.16 | 779-780 | 10,335 | 1 (`:oldgen`) | 85 | 26 MB |

All minor GCs in every run were `gc_by: :newobj`. `RUBY_GC_HEAP_INIT_SLOTS=1000000` didn't change the Ractor's numbers.

In the full HTML benchmark (master 3732ab9a9f), the Ractor's peak footprint kept growing with run length: 28, 43, 51 and 76 MB after 1k, 3k, 9k and 27k passes, while the thread stayed at 24 to 26 MB. At the end of the 27k run, macOS `heap` counted 8.2 MB of live malloc allocations in the Ractor and 9.1 MB on the thread. Yet the zone held 68 MB of dirty `MALLOC_SMALL` pages, and `malloc_zone_pressure_relief` released none of them, which looks like fragmentation. In a separate 27k run, capping `RUBY_GC_OLDMALLOC_LIMIT_MAX` at 16 MB lowered the peak from 72 to 43 MB. Setting `RUBY_GC_HEAP_FREE_SLOTS_MIN_RATIO=0.6` there changed nothing.

## Cause

`objspace_heap_init_bytes` in `gc/default/default.c` gives the main objspace `GC_HEAP_INIT_BYTES` (2.5 MB), and every other objspace `gc_params.ractor_heap_init_bytes`, which defaults to `heap_init_bytes_min()`. In this run that's one page in each size class the Ractor uses.

`gc_sweep_finish_heap` grows a heap only when a sweep leaves fewer free slots than `min_free_slots`, 20% of `MAX(total_slots, init_slots)`. With one page mostly full of live objects, every sweep frees just over that, so the heap never grows. Raising the ratio to 0.6 adds a page in the reduced script, but not in the HTML benchmark.

As far as I can tell, `RUBY_GC_HEAP_INIT_SLOTS` sizes only the main objspace, which would explain why it doesn't help a Ractor. `RUBY_GC_RACTOR_HEAP_INIT_BYTES` does.

## Notes

- This pulls against #22455 and https://github.com/ruby/ruby/pull/19707, which make idle Ractors cheaper by starting their heaps smaller. A small starting heap makes sense for an idle Ractor. What hurts is a busy one that never outgrows it. From someone who doesn't know this code well (at all!), one idea: let a Ractor that keeps allocating grow toward the main heap's starting size, for example once it spends more than some share of its time in GC, so idle Ractors stay small.
- I tested on macOS only. RSS will differ with glibc malloc on Linux; the GC counts and heap pages shouldn't.
