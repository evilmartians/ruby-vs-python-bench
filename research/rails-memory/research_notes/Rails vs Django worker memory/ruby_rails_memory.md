# Why a Rails worker uses the memory it does (Ruby 3.4 to 4.1, Rails 8.x, Linux/glibc)

Context for the reader: the target process is a small blog app on Ruby 4.1.0 with YJIT, Puma 3 threads, Linux glibc, at about 150 MB RSS / 110 MB PSS. Ruby 4.1.0 shipped on Christmas 2026 (ruby/ruby master NEWS.md is already titled 4.2.0, and 4.1.0's notes live at doc/NEWS/NEWS-4.1.0.md). Several fetches were summarized by a small model; quotes below are as returned, and items marked "verify" deserve a check against the primary text before publication.

## Ruby object heap: slots, pages, size pools, GC knobs, and why freed memory stays resident

### Takeaway
Ruby objects live in fixed-size slots on GC-managed heap pages (40-byte RVALUE historically; five size pools of 40 to 640 bytes since 3.2; 12 size pools on 64-bit in 4.1, per its NEWS). A page goes back to the OS only when it is entirely empty, so long-lived objects scattered across pages pin memory; compaction and `Process.warmup` exist to fix that. In multithreaded apps the Ruby heap is often the smaller part of RSS: malloc'd data outside the heap dominates (see the glibc section).

### Cited Findings
- Historically every non-immediate Ruby object occupied a 40-byte RVALUE slot; heap pages were 16 KB (409 slots) and were later increased to 64 KB. — [Shopify Engineering, Ruby Variable Width Allocation](https://shopify.engineering/ruby-variable-width-allocation)
- Variable Width Allocation (VWA), by Peter Zhu, Matt Valentine-House and Aaron Patterson, shipped in Ruby 3.2 with five size pools of 40, 80, 160, 320 and 640 bytes ("powers of two multiples of RVALUE size"); objects go into the smallest slot that fits. VWA covers classes, arrays, strings and objects. — [Shopify Engineering](https://shopify.engineering/ruby-variable-width-allocation); [Feature #18045](https://bugs.ruby-lang.org/issues/18045)
- Under VWA, data still spills to malloc beyond the slot: strings over 615 bytes, arrays with more than 78 elements and objects with more than 78 instance variables store contents via `malloc`; an object that outgrows its slot falls back to malloc until compaction moves it to a bigger pool. — [Shopify Engineering](https://shopify.engineering/ruby-variable-width-allocation)
- VWA's measured effect was mainly speed: railsbench 1.021x, activerecord 1.025x, psych-load 1.098x faster (dev build of 3.2.0). Memory results in Feature #18045 were mixed: 1.025x more memory than master in one test, 1.13x less with glibc in the rdoc-generation test. — [Shopify Engineering](https://shopify.engineering/ruby-variable-width-allocation); [Feature #18045 notes](https://bugs.ruby-lang.org/issues/18045?tab=notes)
- Ruby 3.4: modular GC (build with `--with-modular-gc`, load with `RUBY_GC_LIBRARY`), an experimental MMTk-based GC library (`make modular-gc MODULAR_GC=mmtk`), `GC.config`, and the `rgengc_allow_full_mark` parameter ("When `false` GC will only mark young objects. Default is `true`"). — [Ruby 3.4.0 NEWS](https://github.com/ruby/ruby/blob/v3_4_0/NEWS.md)
- Ruby 3.3 to 3.4 without YJIT: memory dropped about 8% on average on x86-64 (not on arm64) because CRuby stopped eagerly allocating stack space. — [Rails at Scale, YJIT 3.4](https://railsatscale.com/2025-01-10-yjit-3-4-even-faster-and-more-memory-efficient/)
- Ruby 4.0: "GC heaps of different size pools now grow independently, reducing memory usage when only some pools contain long-lived objects"; instance variables move to a new internal "fields" object; the GC no longer maintains an `id2ref` table until first used; larger bignums can stay embedded via VWA; more core classes are write-barrier protected, "which reduces GC overhead". — [Ruby 4.0.0 NEWS](https://raw.githubusercontent.com/ruby/ruby/master/doc/NEWS/NEWS-4.0.0.md)
- Ruby 4.1 (as returned from NEWS-4.1.0.md): "The default garbage collector has been switched from a freelist allocator to a bump pointer allocator"; "On 64-bit platforms, the default GC has 12 size pools instead of 5, as reported by `GC.stat_heap`"; `GC.auto_compact` is now experimental (warns when enabled); `RUBY_GC_HEAP_INIT_SLOTS` and `RUBY_GC_HEAP_<n>_INIT_SLOTS` are replaced by `RUBY_GC_HEAP_INIT_BYTES`, and `RUBY_GC_HEAP_GROWTH_MAX_SLOTS` by `RUBY_GC_HEAP_GROWTH_MAX_BYTES`; `:heap_allocatable_slots` became `:heap_allocatable_bytes`; the default GC now runs per Ractor; new C23-style sized-free allocator functions let the GC "better keep track of memory usage, improving its heuristics". — [Ruby 4.1.0 NEWS](https://raw.githubusercontent.com/ruby/ruby/master/doc/NEWS/NEWS-4.1.0.md). Conflict to verify: the same bump-pointer sentence also appears in the master (4.2.0) NEWS ([master NEWS](https://raw.githubusercontent.com/ruby/ruby/master/NEWS.md)), so which release carries it should be checked against the tagged v4_1_0 NEWS.
- `Process.warmup` (added in Ruby 3.3) on CRuby: "Performs a major GC. Compacts the heap. Promotes all surviving objects to the old generation. Precomputes the coderange of all strings. Frees all empty heap pages and increments the allocatable pages counter by the number of pages freed. Invoke `malloc_trim` if available to free empty malloc pages." The 4.1 docs add that it stops marking methods as cached when first called (so a forked child does not write to pages shared with the parent) and eagerly loads `error_highlight`, `did_you_mean` and `syntax_suggest`. — [Ruby 4.1 Process docs](https://docs.ruby-lang.org/en/4.1/Process.html)
- GitLab's explanation for compaction: partly filled pages cannot be freed, which they identify as the main cause of Ruby's memory growth; `GC.compact` (Ruby 2.7+) packs objects so some pages empty out. GitLab rolled compaction back after a C extension (Hamlit) crashed under it and concluded "the gains don't appear to outweigh the risks"; the post gives no measured savings. — [GitLab blog, Puma nakayoshi_fork and compaction (2021)](https://about.gitlab.com/blog/puma-nakayoshi-fork-and-compaction/)

### Inferences
- "Freed slots do not return memory" follows from the page rule: the docs say only empty heap pages are freed, so a page holding even one live object stays resident. Compaction (in `Process.warmup` or `GC.compact`) is the only mechanism that consolidates them.
- For a small app the GC heap is probably a minority of the 150 MB; byte-based heap tuning (`RUBY_GC_HEAP_INIT_BYTES` in 4.1) mainly trades boot-time GC runs against a larger initial heap and is unlikely to shrink a steady-state worker by more than a few MB.

### Gaps
- No primary measurement found of how 4.1's 12 size pools or bump-pointer allocation change RSS on a Rails app.
- No released-Ruby status found for MMTk beyond "experimental" in 3.4; 4.0 and 4.1 NEWS (as fetched) do not mention MMTk or modular GC.
- Peter Zhu's own blog posts on VWA and GC were not fetched; the Shopify article and the Redmine issue stand in.

## Loaded code footprint: ISeqs, method entries, constants, shapes, inline caches; Bootsnap; Zeitwerk eager loading

### Takeaway
No published source breaks a booted Rails process into "code vs data" in MB. What exists: Ruby-core discussion that IMEMO objects (method entries, ISeqs, bindings) add up in large Rails apps, and Shopify's figures showing that boot-time data (for example Active Record schema caches) is a large, dedupable share. Eager loading moves code into memory before fork so it can be shared.

### Cited Findings
- Sam Saffron, in Feature #16245, argued that the combined footprint of IMEMO types (method entries, ISeqs, bindings) adds up in large Rails apps, and proposed `ObjectSpace.each_iseq` / `memsize_of_all_iseq` APIs; I found no confirmation these were merged. — [Feature #16245](https://redmine.ruby-lang.org/issues/16245)
- `ObjectSpace.count_objects_size` is documented as "incomplete", and `ObjectSpace.count_imemo_objects` counts internal T_IMEMO objects (ISeqs, method entries, etc.) by type. — [Ruby 4.1 ObjectSpace docs](https://docs.ruby-lang.org/en/4.1/ObjectSpace.html)
- Shopify's heap-profiler shows `<iseq>` and `<ment>` IMEMO entries in retained-memory output and recommends starting allocation tracing in `config/boot.rb` for Rails apps. — [Shopify heap-profiler wiki](https://github.com/shopify/heap-profiler/wiki)
- At Shopify, deduplicating Active Record schema information cut "each process memory usage by 114MB"; eager-loading work raised the shared share of memory from "something around 45%" to "about 60%". — [byroot, The Pitchfork Story (2025)](https://byroot.github.io/ruby/performance/2025/03/04/the-pitchfork-story.html)
- YJIT's call threshold defaults to 30 and rises to 120 once the process holds 40,000 ISEQs, which gives a scale for ISeq counts in large apps. — [Ruby 3.4 YJIT docs](https://docs.ruby-lang.org/en/3.4/yjit/yjit_md.html)
- The Rails 8 Dockerfile template runs `bundle exec bootsnap precompile -j 1 app/ lib/` "for faster boot times". — [Rails Dockerfile.tt (main)](https://raw.githubusercontent.com/rails/rails/main/railties/lib/rails/generators/rails/app/templates/Dockerfile.tt)
- `derailed bundle:mem` measures memory per gem at require time, only for Gemfile gems (not app code), default and production groups; the README example shows `TOP: 54.1836 MiB`; another older post shows ~70 MiB TOP with `rails/all` at ~16 MiB. These are pre-Rails-8 figures. — [derailed_benchmarks README](https://raw.githubusercontent.com/zombocom/derailed_benchmarks/main/README.md); [Honeybadger, Profile your gem memory usage with derailed](https://www.honeybadger.io/blog/profile-your-gem-memory-usage-with-derailed/)
- byroot: for Puma or Unicorn the most effective way to cut memory is to make sure it is loaded during boot and never mutated; whenever a lazy cache is updated post-fork, the whole page is invalidated, so caches should be precomputed at the end of boot. — [byroot, The Pitchfork Story](https://byroot.github.io/ruby/performance/2025/03/04/the-pitchfork-story.html); [Feature #18885](https://bugs.ruby-lang.org/issues/18885)

### Inferences
- Bootsnap caches compiled ISeqs and load-path lookups on disk; it shortens boot but the ISeqs it loads still end up in the Ruby heap, so it should not materially change steady-state RSS. (No source measuring Bootsnap's memory effect was found.)
- Zeitwerk eager loading in production (`config.eager_load = true`, the production default) means a worker's code is fully loaded at boot: for a forked Puma setup that is good (shared), for a single-process `WEB_CONCURRENCY=1` worker it simply moves the cost earlier.

### Gaps
- No authoritative MB figure for "ISeqs + method entries + constants + shapes + inline caches" in a typical Rails 8 app. Measuring it would need `ObjectSpace.count_objects_size` / `count_imemo_objects` / `memsize_of` on the target app.
- No published Rails 8 `derailed bundle:mem` output found, so per-gem costs for Solid Queue/Cache/Cable, Propshaft, Turbo, Stimulus, jbuilder are unsourced.

## YJIT (and ZJIT) memory

### Takeaway
YJIT's memory is machine code plus a larger amount of Rust-side metadata. Since Ruby 3.4, `--yjit-mem-size` (default 128 MiB) is a soft cap on both. YJIT 3.3 added about 21% memory on average; 3.4 reduced this substantially (compressed context). For a small app the YJIT cost is bounded by how much code is actually hot, typically well under the cap. ZJIT is declared production-ready in 4.1, with no published memory figures.

### Cited Findings
- Ruby 3.4: "`--yjit-mem-size` introduces a unified memory limit (default 128MiB) to track total YJIT memory usage, providing a more intuitive alternative to the old `--yjit-exec-mem-size` option"; "Compressed context reduces memory needed to store YJIT metadata". — [Ruby 3.4.0 NEWS](https://github.com/ruby/ruby/blob/v3_4_0/NEWS.md)
- `--yjit-mem-size=N`: "soft limit on YJIT memory usage in MiB (default: 128). Tries to limit `code_region_size + yjit_alloc_size`"; `--yjit-exec-mem-size` is a hard limit on `code_region_size` only. Code GC (`--yjit-code-gc`) is off by default since 3.3. Memory-constrained advice: lower `--yjit-mem-size`, enable YJIT after app init (`RubyVM::YJIT.enable`) so boot-only code is not compiled. — [Ruby 3.4 YJIT docs](https://docs.ruby-lang.org/en/3.4/yjit/yjit_md.html)
- "Turning on YJIT with Ruby 3.3 increases memory usage by 21% on average" (Linux/x86-64); with 3.4 "we see a large decrease in memory usage compared to Ruby 3.3 with YJIT enabled" (no percentage given); Shopify production saw "no significant change in memory usage" year over year while serving 80M+ requests per minute on Black Friday. — [Rails at Scale, YJIT 3.4 (Jan 2025)](https://railsatscale.com/2025-01-10-yjit-3-4-even-faster-and-more-memory-efficient/)
- Historical (3.2 era): YJIT overhead was about 3-4x `--yjit-exec-mem-size` in production; Rust-side metadata typically used 2-3x more memory than the generated code at Shopify; "the bulk of the memory used by YJIT is not taken by generated machine code, but rather by metadata". — [Ruby 3.2 YJIT docs](https://ruby-doc.org/3.2/yjit/yjit_md.html); [Rails at Scale, Monitoring YJIT in Production (2023)](https://railsatscale.com/2023-06-05-monitoring-yjit-in-production/); [Rails at Scale, YJIT is the most memory-efficient Ruby JIT (2023)](https://railsatscale.com/2023-11-07-yjit-is-the-most-memory-efficient-ruby-jit/)
- Ruby 4.0 added `mem_size:` and `call_threshold:` options to `RubyVM::YJIT.enable`; ZJIT in 4.0 was "faster than the interpreter, but not yet as fast as YJIT", not recommended for production. — [Ruby 4.0.0 NEWS](https://raw.githubusercontent.com/ruby/ruby/master/doc/NEWS/NEWS-4.0.0.md)
- Ruby 4.1: "ZJIT is now ready for production use, and it is faster than YJIT on many benchmarks"; lightweight frames, frame metadata "materialized only when needed", inlined allocation fast path. YJIT gains a compile-time budget that pauses compilation to spread warmup. No ZJIT memory figures or `--zjit-mem-size` appear in the NEWS. — [Ruby 4.1.0 NEWS](https://raw.githubusercontent.com/ruby/ruby/master/doc/NEWS/NEWS-4.1.0.md)
- The Rails "Tuning performance for deployment" guide still tells readers to tune `--yjit-exec-mem-size` (stale since 3.4) and says only that YJIT uses "some more memory". — [Rails guides](https://guides.rubyonrails.org/tuning_performance_for_deployment.html)

### Inferences
- For a small blog, compiled code plus metadata is likely in the low tens of MB, below the 128 MiB cap; `RubyVM::YJIT.runtime_stats` (`code_region_size`, `yjit_alloc_size`) on the target process would give the exact share of the 150 MB.
- YJIT memory is per process and written after fork, so it is private (counts fully in PSS) in every Puma worker.

### Gaps
- No 3.4/4.x production multiplier for metadata vs code; no per-process MiB figure in the 3.4 post.
- No ZJIT memory measurements found.
- Unverified (not fetched this session): Rails 7.2+ enables YJIT through `config.yjit` after initialization rather than via `RUBY_YJIT_ENABLE`; the Dockerfile template contains no `RUBY_YJIT_ENABLE` line.

## glibc malloc: arenas, fragmentation, MALLOC_ARENA_MAX, jemalloc, malloc_trim

### Takeaway
In multithreaded Ruby on glibc, per-thread arenas (up to 8x cores on 64-bit) and glibc's reluctance to return free pages inflate RSS, sometimes doubling it. `MALLOC_ARENA_MAX=2` recovers most of it at small CPU cost; jemalloc does better and is what Rails 8's generated Dockerfile ships with (via `LD_PRELOAD`).

### Cited Findings
- "The glibc default number of memory pools on 64bit systems is 8 times the number of CPU cores"; Heroku recommends `MALLOC_ARENA_MAX=2` and has set it by default for apps deployed after September 24, 2019; "Not setting `MALLOC_ARENA_MAX` gives the best performance, but may mean higher memory use"; the page gives no measurements and says the testing "was performed a long time ago". — [Heroku Dev Center, Tuning glibc memory behavior](https://devcenter.heroku.com/articles/tuning-glibc-memory-behavior)
- Nate Berkopec (Dec 2017): Heroku's Cedar-14 (glibc 2.19) numbers relative to pre-arena Cedar-10: unlimited arenas 1.73x memory / 0.9x response time; `MALLOC_ARENA_MAX=2` 0.87x memory / 1.03x response time; `=1` 0.86x memory / 1.15x response time. A client's Sidekiq processes went from ~1 GB to ~512 MB with `=2`. On CodeTriage's Sidekiq workers, glibc with `=2` still used almost 4x the memory of jemalloc. Mechanism: Ruby releases the GVL during I/O so threads malloc concurrently; each arena is a separate bin that cannot be combined, so fragmentation grows. — [Speedshop, Malloc can double multi-threaded Ruby program memory usage](https://www.speedshop.co/2017/12/04/malloc-doubles-ruby-memory.html) (historical, pre-3.2)
- Hongli Lai (2019, Ruby 2.6): in a multithreaded test, process memory was 230 MB while Ruby's heap accounted for 7 MB; the main cause was glibc not returning entirely free OS pages, "Fragmentation turns out to be mostly a red herring". Calling `malloc_trim(0)` during GC cut average memory from 230 MB to 60 MB; `MALLOC_ARENA_MAX=2` gave 53 MB. — [Hongli Lai, What causes Ruby memory bloat?](https://www.joyfulbikeshedding.com/blog/2019-03-14-what-causes-ruby-memory-bloat.html) (historical; `Process.warmup` in 3.3+ calls `malloc_trim` once, at warmup, per the [Process docs](https://docs.ruby-lang.org/en/4.1/Process.html))
- Rails 8 Dockerfile template: "# Set production environment variables and enable jemalloc for reduced memory usage and latency", symlinks `libjemalloc.so.2` and sets `LD_PRELOAD="/usr/local/lib/libjemalloc.so"`; base image `ruby:$RUBY_VERSION-slim`; no `MALLOC_ARENA_MAX`. — [Rails Dockerfile.tt (main)](https://raw.githubusercontent.com/rails/rails/main/railties/lib/rails/generators/rails/app/templates/Dockerfile.tt)
- Rails guide: multithreaded Puma on the default Linux allocator "can lead to an unexpected increase in memory usage"; "it is highly recommended to configure Ruby to use an alternative memory allocator" (jemalloc); fallback `MALLOC_ARENA_MAX=2`, which "might make Ruby slower". No figures. — [Rails guides, Tuning performance for deployment](https://guides.rubyonrails.org/tuning_performance_for_deployment.html)
- Berkopec recommended jemalloc 3.6 at the time because 4.x interacted poorly with Transparent Huge Pages. — [Speedshop (2017)](https://www.speedshop.co/2017/12/04/malloc-doubles-ruby-memory.html)

### Inferences
- With 3 Puma threads on a small app and glibc, arena bloat is limited but real: the worker may hold several arenas' worth of free-but-resident pages. A run with `LD_PRELOAD` jemalloc or `MALLOC_ARENA_MAX=2` is the cheapest experiment to size this share of the 150 MB.
- A comparison against a Python worker should state the allocator on both sides; the Rails default container already uses jemalloc, so a glibc-measured Rails worker is not the configuration Rails ships.

### Gaps
- The Medium/Ruby Inside "How we halved our memory consumption in Rails with jemalloc" post returned 403; no current (Ruby 3.4+/4.x) published glibc vs jemalloc measurement on a Rails app was found.
- Mike Perham's jemalloc posts were not fetched.

## Copy-on-write with forked Puma workers

### Takeaway
Preloading shares boot memory between workers, but GC marking, object flag writes, inline caches and lazy caches dirty 4 KiB pages after fork, so the shared share erodes. Shopify reached about 60% shared on its monolith; `Process.warmup` before fork cut per-worker Private_Dirty by 29 to 40% in GitLab's measurements. PSS splits shared pages across sharers, so PSS < RSS in proportion to what stays shared.

### Cited Findings
- Puma README: preloading "reduces total memory usage of your application via an operating system feature called copy-on-write". — [Puma README](https://raw.githubusercontent.com/puma/puma/main/README.md)
- One mutated inline cache invalidates an entire 4 KiB page, including immutable objects on it. Shopify's monolith runs 36 workers per container; 1 GiB loaded at boot and never mutated costs each worker ~28 MiB. Shared memory rose from ~45% to ~60% of total after eager-loading work (expected ~80%). Reforking (Pitchfork) cut memory 30% and latency 9%. Synthetic PSS test: initial 246,380 kB, after fork 121,590 kB, after the child warms a constant cache 205,688 kB; warming before fork kept the child at 124,240 kB. Micro-benchmark: Puma `-w 2 -t 2 --preload` 207.5 MiB per worker / 601.6 MiB cluster vs Pitchfork 62.6 MiB / 320.3 MiB (author: "extreme micro-benchmark", not indicative of production). — [byroot, The Pitchfork Story (Mar 2025)](https://byroot.github.io/ruby/performance/2025/03/04/the-pitchfork-story.html)
- GitLab draft MR (unmerged; local measurements; Ruby 3.3.13, one worker): `Process.warmup` before fork took worker Private_Dirty after the first request from 197 to 122 MB (-38%), after 100 requests from ~344 to ~245 MB (-29%), worker PSS after 100 requests 890 to 823 MB (-8%), master Private_Dirty -40%, PSS master+1 worker 1,722 to 1,598 MB (-7%). Puma cluster mode, 2 workers, `preload_app!`, Ruby 3.3.9: per-worker Private_Dirty 425 to 256 MB; PSS master+2 workers 2,305 to 1,905 MB. — [GitLab MR !273313](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273313)
- Nakayoshi fork: before forking, Puma runs minor GCs to promote long-lived objects to the old generation, so they are not re-marked (written) after fork. GitLab published no measured savings. — [GitLab blog (2021)](https://about.gitlab.com/blog/puma-nakayoshi-fork-and-compaction/)
- `Process.warmup` promotes surviving objects to old gen, compacts, precomputes string coderanges, frees empty pages, calls `malloc_trim`, and (4.1 docs) stops marking methods as cached on first call so forked children do not write to shared pages. — [Ruby 4.1 Process docs](https://docs.ruby-lang.org/en/4.1/Process.html)
- Rails guide: "processes only share a fraction of their memory via copy-on-write"; more processes per server use less memory per core ("2 servers with 32 Ruby processes each will use less memory per CPU core than 16 servers with 4 Ruby processes each"). — [Rails guides](https://guides.rubyonrails.org/tuning_performance_for_deployment.html)

### Inferences
- The target's 150 MB RSS / 110 MB PSS implies about 40 MB of pages counted as shared (each shared page is divided among sharers in PSS). With a master and N workers, PSS per worker falls as N grows only for pages that stay clean; YJIT code, per-request garbage and malloc arenas are always private.
- Ruby's mark bits live outside object slots in modern CRuby (bitmap per page), which is why the remaining CoW breakers are object flag writes (age/promotion), inline caches, lazily computed fields and compaction moves rather than marking itself. This is background knowledge; no fetched source states the bitmap detail, so verify before citing.

### Gaps
- No published Rails 8 / Ruby 4.x figure for "fraction shared" on a small app.
- No source quantified Puma's own per-thread overhead (thread stack plus per-thread allocations); the Rails guide states only that more threads increase memory.

## Rails framework footprint and Rails 8 default gems

### Takeaway
No authoritative Rails 8 measurement of `require "rails/all"` vs a minimal stack, or of Solid Queue/Cache/Cable, Propshaft, Turbo, Stimulus or jbuilder per-gem cost, was found. Older derailed outputs put `rails/all` at ~16 MiB and a whole Gemfile at 54 to 70 MiB at require time.

### Cited Findings
- `derailed bundle:mem` TOP examples: 54.18 MiB (README) and ~70 MiB with `rails/all` ~16 MiB (older blog); `rails/all` being required by the tool can show railties an app never loads; `derailed perf:mem` is suggested for app-level measurement. — [derailed_benchmarks README](https://raw.githubusercontent.com/zombocom/derailed_benchmarks/main/README.md); [Honeybadger](https://www.honeybadger.io/blog/profile-your-gem-memory-usage-with-derailed/)
- The Rails 8 Dockerfile ships jemalloc and Bootsnap precompile, not `MALLOC_ARENA_MAX`. — [Rails Dockerfile.tt](https://raw.githubusercontent.com/rails/rails/main/railties/lib/rails/generators/rails/app/templates/Dockerfile.tt)
- Rails' default generated Puma config uses 3 threads per process. — [Rails guides](https://guides.rubyonrails.org/tuning_performance_for_deployment.html)

### Inferences
- In a web worker, Solid Queue's code loads only if referenced at boot (its supervisor and workers are separate processes unless run in Puma via the plugin); Solid Cache and Solid Cable load as Active Record models. Their per-gem cost is likely small relative to Active Record and Action Pack, but this is unmeasured here.

### Gaps
- No Rails 8 derailed output; the report writer should either measure (`bundle exec derailed bundle:mem` on the benchmark app) or present the 54 to 70 MiB figures as pre-Rails-8 history.

## Typical published memory per Puma worker for real Rails apps

### Takeaway
Published real-world figures span an order of magnitude and depend on app size: GitLab workers are 800+ MB PSS; Shopify's micro-benchmark Puma worker was 207 MiB; Sidekiq processes reported at 300 MB growing to 1 GB on glibc. A 150 MB small-app worker is at the low end of that range.

### Cited Findings
- GitLab (Ruby 3.3): worker PSS ~820 to 890 MB after 100 requests; master RSS ~1,360 to 1,380 MB. — [GitLab MR !273313](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273313)
- Puma `-w 2 -t 2 --preload` micro-benchmark: 207.5 MiB per worker. — [byroot](https://byroot.github.io/ruby/performance/2025/03/04/the-pitchfork-story.html)
- Sidekiq client processes: ~300 MB at start, ~1 GB after hours on default glibc, ~512 MB with `MALLOC_ARENA_MAX=2` (2017). — [Speedshop](https://www.speedshop.co/2017/12/04/malloc-doubles-ruby-memory.html)
- Shopify: AR schema dedup alone saved 114 MB per process, which gives a sense of scale for large monoliths. — [byroot](https://byroot.github.io/ruby/performance/2025/03/04/the-pitchfork-story.html)

### Inferences
- A plausible decomposition of the target's 150 MB RSS, to be confirmed by measurement: Ruby VM and libruby text/data plus loaded gems' heap objects and ISeqs (the bulk), YJIT code and metadata (tens of MB at most, capped at 128 MiB), malloc'd strings/arrays/arena slack (larger on glibc than jemalloc), and per-thread stacks. Tools to split it: `GC.stat` / `GC.stat_heap` (heap pages times page size), `ObjectSpace.memsize_of_all`, `RubyVM::YJIT.runtime_stats`, and `/proc/<pid>/smaps_rollup` (Rss, Pss, Shared_Clean, Private_Dirty).

### Gaps
- No recent (Rails 7.2/8, Ruby 3.4+) public per-worker figure for a small app found from an authoritative source; Nate Berkopec's current guidance (speedshop) on per-worker sizing was not fetched.
- Puma per-thread overhead remains unquantified in the sources found.
