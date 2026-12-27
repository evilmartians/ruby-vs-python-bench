# Rails vs Django worker memory: published comparisons, production figures, mitigations

Scope: what independent and production sources say about Rails vs Django (and Ruby vs CPython) process memory; whether "a Rails worker uses about 2.7x the memory of a Django worker while serving 1.3 to 1.5x the requests per CPU" matches published experience; which mitigations reduce Rails worker memory and by how much. Researched December 26, 2026.

## 1. Head-to-head measurements (TechEmpower, Benchmarks Game, Rails vs Django)

### Takeaway
No controlled, recent, methodology-disclosed Rails vs Django per-worker memory study exists. The closest is a December 2026 vendor benchmark (Laravel) in which Rails used about 1.7x the peak container RAM of Django while serving about 1.4x the peak RPS and using about 27% less CPU at a fixed 50 RPS: the same shape as our observation, a smaller memory gap. At the interpreter level (Benchmarks Game, Ruby 3.4 + YJIT vs CPython 3.13) neither language uses consistently less memory; it depends on the program.

### Cited Findings
**Laravel framework benchmark (published Dec 1, 2026; vendor source, weigh accordingly)**
- Same two-endpoint JSON API (paginated list + single fetch, 80/20) built in each framework, each app on a Laravel Cloud "Pro 4 GiB" instance, MySQL 4 GiB, k6 ramp 1 to 2,000 RPS over 20 min, plus a 50 RPS steady state for 5 min — [Laravel blog](https://laravel.com/blog/laravel-rust-benchmark)
- Ramp test: Rails best 10s window 253 RPS, p50 121 ms, p99 283 ms, RAM 252M; Django 183 RPS, p50 689 ms, p99 987 ms, RAM 147M — [Laravel blog](https://laravel.com/blog/laravel-rust-benchmark)
- Steady state at 50 RPS: Rails CPU 20.5% (19 to 21%), RAM 119M; Django CPU 28.1%, RAM 111M. CPU and RAM are the highest values recorded across the run — [Laravel blog](https://laravel.com/blog/laravel-rust-benchmark)
- Configuration per the benchmark repo: Rails 8.1 on Puma with `WEB_CONCURRENCY=0` (single process) and `RAILS_MAX_THREADS=3`; Django 5.2 + DRF on Gunicorn `--workers 2 --worker-class sync --threads 1`. Ruby and Python versions, YJIT and jemalloc are not stated — [laravel-framework-benchmarking-2026 repo](https://github.com/laravel/laravel-framework-benchmarking-2026)

**Benchmarks Game, fastest program per benchmark (Ruby 3.4.0dev 2024-12-25 with +YJIT +PRISM vs Python 3.13.0, x86_64 Linux); memory in KB** — [Benchmarks Game Ruby vs Python 3](https://benchmarksgame-team.pages.debian.net/benchmarksgame/fastest/ruby-python3.html)
- n-body (near-baseline footprint): Ruby 18,346 KB vs Python 12,198 KB; Ruby 166.67 s vs Python 372.41 s
- fannkuch-redux: Ruby 23,679 vs Python 28,701; spectral-norm: 43,725 vs 34,693; mandelbrot: 118,436 vs 62,173
- fasta: Ruby 119,271 vs Python 1,190,347 (Python 10x more); k-nucleotide: 478,077 vs 674,185
- binary-trees (allocation-heavy): Ruby 2,280,051 vs Python 460,771 (Ruby about 5x more), Ruby 18.86 s vs Python 33.37 s; reverse-complement: Ruby 3,079,053 vs Python 523,801
- pidigits and regex-redux: the fastest Python programs are flagged for FFI/unsafe code (1.35 s and 1.41 s vs Ruby 17.94 s and 12.42 s), so they compare C libraries more than interpreters
- Memory per program differs by which program variant is fastest (often multi-process versions), so the column measures program design as much as runtime

**TechEmpower**
- TechEmpower's published UI ranks by requests per second; per-test memory and CPU stats exist only in the raw results archive, which the third-party tfbvis project aggregates — [search summary of tfbvis](https://github.com/ajdust/tfbvis). I found no published analysis of Rails vs Django memory from TechEmpower data.

**Older anecdotes (pre-2023, likely outdated)**
- 2013 python-list thread: minimal Django under uWSGI about 11 MB master + 9.4 MB per worker; a Rails Passenger process about 60 MB. Python 2 / Ruby 1.9-2.0 era — [python-list 2013](https://www.python.org/pipermail/python-list/2013-June/800713.html)
- SSD Nodes guide: a minimal Django Gunicorn worker on Python 3.12 at 78 MB RSS (admin disabled) / 96 MB (admin enabled), PSS 47 / 58 MB; it warns that summing RSS across forked workers overstates usage and that peak is commonly about 2x idle — [SSD Nodes](https://www.ssdnodes.com/learn/django-vs-flask-on-a-vps)

### Inferences
- Laravel's numbers line up with our observation's shape. Rails served about 1.38x the peak RPS of Django (253/183), and at a fixed 50 RPS Django used about 1.37x Rails' CPU (28.1/20.5), which matches "1.3 to 1.5x requests per CPU". The memory ratio was 1.7x at the container level, but the processes differ: Rails was one Puma process with 3 threads, Django a Gunicorn master plus 2 workers. Per process, Rails at 252 MB vs Django at about 49 MB per process (147/3) would be about 5x; per serving process (excluding master) roughly 3x. So "about 2.7x per worker" sits inside the range this benchmark implies.
- The interpreters themselves start near each other (n-body: about 18 MB vs 12 MB, i.e. about 1.5x), so most of a 2.7x gap at the worker level must come from the framework and app (Rails loads far more code and objects at boot), threads per process (Puma's 3 threads each hold their own working set) and allocator fragmentation, not the bare VM.
- Python's binary-trees advantage (5x less memory) reflects reference counting freeing objects immediately while Ruby's tracing GC lets the heap grow between collections; this is the same mechanism that makes Ruby workers grow to a higher steady state.

### Gaps
- No peer-reviewed or independent (non-vendor) Rails vs Django memory benchmark with disclosed versions, YJIT and allocator settings was found.
- Laravel's Ruby/Python versions, YJIT and jemalloc state, and whether RAM is RSS of the container or of the app process are not published.
- TechEmpower per-framework memory numbers would require pulling the raw results archive; not done.

## 2. Production per-worker figures (Rails and Django companies)

### Takeaway
Large Rails apps run at hundreds of MB to over 1 GB per worker: GitLab budgets about 1 GB unique memory per Puma worker with a 1,500 MB kill limit and about 1.7 GB RSS measured; Discourse budgets about 512 MB per Unicorn; Sidekiq's maintainer says 300 to 500 MB is typical. Django companies publish few per-worker figures; the ones that exist (Instagram 2017) describe hundreds of MB per uWSGI worker with heavy copy-on-write sharing, and Rippling (2025) cut Django memory 70% by fixing fork sharing. Per-worker numbers from large apps mostly measure app size, not language.

### Cited Findings
**GitLab (Rails, Puma)**
- Linux package default per-worker memory limit 1,500 MB (`per_worker_max_memory_mb`); Helm chart instead restarts a worker whose unique memory exceeds 3x the primary's unique memory — [GitLab Puma docs](https://docs.gitlab.com/administration/operations/puma/)
- Auto-sizing reserves 1.5 GB for other processes and allows "approximately 1 GB per Puma worker" of unique memory; worked example has about 850 MB shared with the primary — [GitLab Puma docs](https://docs.gitlab.com/administration/operations/puma/)
- Sizing table: 2 CPU/8 GB → 2 workers; 4 CPU/4 GB → 2; 4 CPU/8 GB → 4; 8 CPU/8 GB → 6; 8 CPU/16 GB → 8 (worker count = min(CPUs, workers that fit in RAM)) — [GitLab Puma docs](https://docs.gitlab.com/administration/operations/puma/)
- Threads: 1 on machines with at most 2 GB, 4 above; under 4 GB RAM GitLab suggests single mode (`worker_processes = 0`), which saves "hundreds of MB" — [GitLab Puma docs](https://docs.gitlab.com/administration/operations/puma/)
- Measured (GitLab 19.5 test, Ruby 3.3.12, 2 workers, about 4,700 requests): RSS about 1,700 MiB per worker, of which 621 to 626 MiB shared with master and 1,030 to 1,115 MiB private — [GitLab work item 634879](https://gitlab.com/gitlab-org/gitlab/-/work_items/634879)
- GitLab's Sidekiq memory killer default soft limit 2,000,000 KB (about 2 GB) RSS with a 15-minute grace — [GitLab Sidekiq memory killer](https://docs.gitlab.com/administration/sidekiq/sidekiq_memory_killer/)

**Discourse (Rails, Unicorn)**
- Forum guidance: one worker per CPU core with at least 512 MB RAM per worker; a tuning thread measured each added Unicorn costing about 0.5 GB free memory; minimum 2 GB RAM + 2 GB swap — [Discourse Meta rescaling](https://meta.discourse.org/t/rescaling-the-server-which-configs-need-to-be-changed-unicorn-workers-memory-etc/252788/2); [Discourse Meta Unicorn tuning](https://meta.discourse.org/t/-/51514/1). These are forum posts, not official docs; dates vary, several pre-2023.

**Sidekiq / general Rails**
- Smallest Sidekiq process about 30 MB; "a typical Sidekiq process running Rails and your application will use 300-500 MB", 1 to 2 GB not unusual — [Sidekiq wiki: Memory](https://github.com/sidekiq/sidekiq/wiki/Memory)

**Mastodon (Rails)**
- Docs: "A larger number of threads maxes out your CPU first, a larger number of processes maxes out your RAM first"; older default 2 workers x 5 threads. No published MB per worker — [Mastodon scaling docs](https://docs.joinmastodon.org/admin/scaling/)

**Shopify / GitHub / 37signals**
- I found no published per-worker MB figure from Shopify, GitHub or 37signals in this pass. Shopify reports YJIT memory overhead is "no longer an issue for our production deployments" (2023) and Storefront Renderer saw "no significant change in memory usage" moving to YJIT 3.4 — [Shopify Engineering](https://shopify.engineering/ruby-yjit-is-production-ready); [Rails at Scale, Jan 2025](https://railsatscale.com/2025-01-10-yjit-3-4-even-faster-and-more-memory-efficient/)

**Instagram (Django, uWSGI) — 2017, Python 3.5/3.6 era, possibly outdated**
- Disabling/freezing GC raised shared memory per worker from 140 MB to 225 MB, cut host memory by 8 GB per machine and saved 25% RAM across the Django fleet — [Instagram Engineering, Dismissing Python GC](https://instagram-engineering.com/dismissing-python-garbage-collection-at-instagram-4dca40b29172)
- Led to `gc.freeze()` in CPython 3.7; Meta later built immortal objects (2023) to further cut private memory in forked workers — [Instagram: COW-friendly GC](https://instagram-engineering.com/copy-on-write-friendly-python-garbage-collection-ad6ed5233ddf); [Meta engineering 2023](https://engineering.fb.com/2023/08/15/developer-tools/immortal-objects-for-python-instagram-meta)

**Rippling (Django monolith, 17M+ LoC, Gunicorn) — Oct 28, 2025**
- Moving to Gunicorn `--preload` + `gc.collect(); gc.freeze()` before fork + jemalloc via LD_PRELOAD + `max_requests`: 40%+ memory saving in a 3-worker proof of concept, 70%+ fleet-wide, 3 to 4x workers per pod (up to 48), 30% cost reduction. No absolute MB per worker given — [Rippling blog](https://www.rippling.com/blog/rippling-gunicorn-pre-fork-journey-memory-savings-and-cost-reduction)

**Frappe (Python framework, Gunicorn)**
- Freezing GC before fork alone cut memory about 31% in a 24-worker config sharing about 40 MB per worker — [Frappe blog](https://frappe.io/blog/engineering/reducing-memory-footprint-of-frappe-framework)

**Zulip (Django)**
- Requirements: at least 2 GB RAM; 4 GB at 25+ DAU, 8 GB at 100+, 16 GB at 400+, 32 GB at 2,000+; Django "dominates the resource requirements". No per-process figure — [Zulip requirements](https://zulip.readthedocs.io/en/latest/production/requirements.html)

### Inferences
- Both ecosystems hit the same wall at scale: forked workers lose copy-on-write sharing, private memory grows, and companies add memory killers (GitLab, Sidekiq) or `max_requests` (Rippling). Rippling's 70% Django saving shows Django fleets also run memory-bound when fork sharing is broken.
- GitLab's 1 GB unique memory per worker is the clearest published Rails production number, but GitLab is one of the largest Rails codebases; a typical app worker is the 300 to 500 MB Sidekiq-wiki range.

### Gaps
- No current MB-per-worker figures found for Shopify, GitHub, Basecamp/HEY/ONCE, Sentry, PostHog, Saleor or Read the Docs.
- No apples-to-apples production comparison of one company running both stacks.

## 3. Mitigations for Rails worker memory, with numbers

### Takeaway
The measurable levers, largest first: a better allocator (jemalloc, now in the Rails 8 default Dockerfile, or `MALLOC_ARENA_MAX=2`), preserving copy-on-write (preload, Ruby 3.4's call-cache fix, `Process.warmup`), and choosing threads vs processes. Allocator fixes report 15% to 4x depending on thread count and fragmentation; the Ruby 3.3 → 3.4 move saves about 8% without YJIT plus about 115 MiB per worker for apps hit by the 3.3 copy-on-write regression; YJIT costs about 21% more memory on 3.3 and slightly less on 3.4.

### Cited Findings
**jemalloc / MALLOC_ARENA_MAX**
- The Rails `main` Dockerfile template installs jemalloc and sets `LD_PRELOAD="/usr/local/lib/libjemalloc.so"`, commented "enable jemalloc for reduced memory usage and latency" — [railties Dockerfile.tt](https://raw.githubusercontent.com/rails/rails/main/railties/lib/rails/generators/rails/app/templates/Dockerfile.tt)
- Rails guide: "running Puma with multiple threads can lead to an unexpected increase in memory usage caused by memory fragmentation"; jemalloc is preferred; `MALLOC_ARENA_MAX=2` is the fallback but "might make Ruby slower" — [Rails Guides: Tuning Performance for Deployment](https://guides.rubyonrails.org/tuning_performance_for_deployment.html)
- Heroku testing (glibc 2.19): unlimited arenas 1.73x baseline memory; `MALLOC_ARENA_MAX=2` 0.87x memory at 1.03x response time; `=1` 0.86x at 1.15x — cited in [Speedshop, Dec 2017](https://www.speedshop.co/2017/12/04/malloc-doubles-ruby-memory.html) (2017, Ruby 2.4 era)
- Speedshop: fragmentation can use 2 to 4x memory; a client's Sidekiq processes went from about 1 GB to about 512 MB with `MALLOC_ARENA_MAX=2`; demo job 15% lower; on CodeTriage, `MALLOC_ARENA_MAX=2` still used almost 4x jemalloc's memory — [Speedshop](https://www.speedshop.co/2017/12/04/malloc-doubles-ruby-memory.html)
- Mike Perham: 40 GB of Sidekiq processes shrank to 9 GB after jemalloc (field report, 2018) — [mikeperham.com](https://mikeperham.com/2018/04/25/taming-rails-memory-bloat)
- Heroku defaults new Ruby apps to `MALLOC_ARENA_MAX=2`, and notes the setting has no effect when jemalloc is in use — [Heroku changelog](https://devcenter.heroku.com/changelog-items/1683); [Heroku: tuning glibc memory behavior](https://devcenter.heroku.com/articles/tuning-glibc-memory-behavior)
- Counter-data: a synthetic fragmentation script on ruby-core showed glibc default 852 MB, `MALLOC_ARENA_MAX=2` 1,261 MB, jemalloc 3.6 967 MB (and jemalloc slower); another run showed 2.83 GB → 2.31 GB (about 18%) with `=2` — [Ruby Feature #14759](https://bugs.ruby-lang.org/issues/14759?tab=notes) (2018, Ruby 2.5)

**Copy-on-write: preload, Ruby 3.4, Process.warmup**
- Ruby 3.3 rewrites every inactive method call cache on each major GC, forcing copy-on-write. GitLab measured about 115 MiB extra private memory per Puma worker since moving to Ruby 3.3 (GitLab 18.9): pages copied during first major GC 107 MiB on Ruby 3.2.8 vs about 220 MiB on 3.3.10; with the fix, private memory fell from 1,030-1,115 to 939-1,007 MiB per worker. The fix (ruby/ruby 9d6b8806) is in Ruby 3.4, not backported to 3.3. Estimated 0.6 GiB per 2k-reference node, 3 GiB per 10k node — [GitLab work item 634879](https://gitlab.com/gitlab-org/gitlab/-/work_items/634879)
- `Process.warmup` (Ruby 3.3+) before forking: a draft GitLab MR reports USS down about 100 MB per worker after 100 requests, measured locally; unmerged — [GitLab MR 273313](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273313)
- `Process.warmup` forces a major GC, compacts the heap and promotes survivors to old generation; Ruby docs say these optimizations are implementation-dependent — [DEV Community 2025](https://dev.to/katz/why-rails-app-memory-bloat-happens-causes-and-solutions-2025-edition-3g61); [Process.warmup docs](https://rubydoc.info/stdlib/core/Process.warmup)
- GitLab earlier used "nakayoshi fork" + GC compaction before fork to raise sharing (2021, Ruby 2.7) — [GitLab blog, Apr 2021](https://about.gitlab.com/blog/puma-nakayoshi-fork-and-compaction)
- Rails guide: "Ruby memory usage benefits from economies of scale thanks to copy-on-write": 2 servers x 32 processes use less memory per core than 16 servers x 4 — [Rails Guides](https://guides.rubyonrails.org/tuning_performance_for_deployment.html)

**Threads vs processes**
- Rails default 3 threads per process; a process "only share[s] a fraction of their memory via copy-on-write, so one additional process uses more memory than an additional thread would" — [Rails Guides](https://guides.rubyonrails.org/tuning_performance_for_deployment.html)
- GitLab: single mode saves "hundreds of MB" on under-4 GB machines, at a throughput cost — [GitLab Puma docs](https://docs.gitlab.com/administration/operations/puma/)

**YJIT**
- Enabling YJIT on Ruby 3.3 raises memory about 21% on average (Linux x86-64); Ruby 3.3 → 3.4 without YJIT cuts memory about 8% on average (x86-64, not arm64); YJIT 3.4 uses "slightly less memory than YJIT 3.3" — [Rails at Scale, Jan 10, 2025](https://railsatscale.com/2025-01-10-yjit-3-4-even-faster-and-more-memory-efficient/)
- Ruby 3.4 adds `--yjit-mem-size=N` to cap YJIT's total memory — [YJIT docs 3.4](https://docs.ruby-lang.org/en/3.4/yjit/yjit_md.html)
- Rails guide recommends YJIT unless memory truly cannot be spared, and suggests capping exec memory before disabling it — [Rails Guides](https://guides.rubyonrails.org/tuning_performance_for_deployment.html)

**Ruby 4.0 (released Dec 25, 2025)**
- A Ruby core developer acknowledged "more memory usage with 4.0.0 compared to 3.4.7" in a Rails/Devise test, called it expected, and said the team was working on reducing it; the related performance-degradation report was closed Dec 12, 2025 — [Ruby Bug #21696](https://bugs.ruby-lang.org/issues/21696)
- Secondary coverage says 4.0 grows GC heaps for different size pools independently to reduce footprint — [@IT (Japanese)](https://atmarkit.itmedia.co.jp/ait/articles/2601/26/news061.html); not verified against NEWS
- Unverified blog claim: Ruby 4.1.0-preview2 at 96 MB on railsbench, 18.4 MB below 4.0 — [braindetox.kr](https://braindetox.kr/posts/ruby_4_1_memory_usage_reduction.html)

### Inferences
- If our Rails measurement ran without jemalloc on glibc with 3+ threads, allocator fragmentation alone can plausibly explain a large share of the 2.7x; this is the first thing to control for before publishing the ratio.
- Ruby version matters for a fair test: Ruby 3.3 carries the ~115 MiB per-worker copy-on-write regression (in a large app), 3.4 is about 8% leaner than 3.3, and 4.0 is reported to use somewhat more than 3.4.7.
- Python fleets use the same fixes (jemalloc, preload, gc.freeze), so an apples-to-apples test should apply each stack's standard memory hygiene.

### Gaps
- No controlled, recent (Ruby 3.4/4.0) benchmark of jemalloc vs glibc vs `MALLOC_ARENA_MAX=2` on a real Rails app; most numbers are 2017-2018 (Ruby 2.4-2.5).
- No measured numbers found for removing unused Rails frameworks, Bootsnap's memory effect, or puma_worker_killer's fleet savings.
- Official Ruby 4.0 NEWS memory figures not retrieved.

## 4. Is memory a real cost driver for Rails hosting?

### Takeaway
Yes on PaaS plans that sell small RAM per CPU: Heroku Standard-2X has 1 GB and Performance-M 2.5 GB, Fly shared-cpu presets start at 256 MB to 1 GB per vCPU. At 300 to 500 MB per Rails worker, these plans cap worker count by RAM before CPU. On general-purpose cloud VMs (4 GiB per vCPU) CPU is usually the limit unless workers exceed about 1 GB, as GitLab's do.

### Cited Findings
- Heroku: Standard-2X 1 GB RAM, $50/mo; Performance-M 2.5 GB, dedicated, $250/mo (2 vCPU per a Heroku changelog); Performance-L 14 GB $500; Performance-L-RAM 30 GB $500 — [Heroku dyno sizes](https://devcenter.heroku.com/articles/dyno-size); [Heroku changelog 696](https://devcenter.heroku.com/changelog-items/696)
- Fly.io (cheapest regions): shared-cpu-1x 256 MB $2.19, 512 MB $3.69, 1 GB $6.70; shared-cpu-2x 2 GB $13.39; performance-1x 2 GB $33; performance-2x 4 GB $66; extra RAM $6/GB/month — [Fly.io pricing](https://docs.fly.io/about/pricing)
- AWS general purpose: m7i.large 2 vCPU / 8 GiB, m7i.xlarge 4 / 16 GiB, m8g.large 2 / 8 GiB (4 GiB per vCPU) — [AWS EC2 general purpose specs](https://docs.aws.amazon.com/ec2/latest/instancetypes/gp.html)
- Rails guide: "some hosting solutions may only offer a relatively small amount of memory (RAM) per CPU core", which can limit process count — [Rails Guides](https://guides.rubyonrails.org/tuning_performance_for_deployment.html)
- GitLab sets worker count to min(CPUs, workers that fit in RAM); on 8 CPU / 8 GB it runs 6 workers, i.e. memory-bound — [GitLab Puma docs](https://docs.gitlab.com/administration/operations/puma/)
- Mastodon: more processes "max out your RAM first" — [Mastodon scaling docs](https://docs.joinmastodon.org/admin/scaling/)

### Inferences
- On Fly, the RAM premium is cheap: extra RAM at $6/GB/month vs a performance vCPU with 2 GB at $33. A Rails worker needing 300 MB more than a Django worker costs about $1.80/month per worker there; if Rails also serves 1.3 to 1.5x requests per CPU, the CPU saving outweighs the RAM cost on that price sheet.
- On Heroku Standard-2X (1 GB), a 400 MB Rails worker fits 2 per dyno while a 150 MB Django worker fits 5 or more; there memory, not CPU, sets cost.

### Gaps
- Render and AWS compute-optimized (C-family, 2 GiB per vCPU) RAM ratios not retrieved in this pass.

## 5. Counter-evidence: where Python/Django uses as much or more memory

### Takeaway
Python is not uniformly leaner. In the Benchmarks Game, Python used more memory than Ruby on fasta (10x), k-nucleotide and fannkuch-redux. Django fleets suffer the same copy-on-write loss and fragmentation (Instagram, Rippling), and Celery's prefork pool can multiply memory by process count.

### Cited Findings
- Benchmarks Game (Ruby 3.4 + YJIT vs Python 3.13): fasta Ruby 119 MB vs Python 1.19 GB; k-nucleotide 478 MB vs 674 MB; fannkuch-redux 23.7 MB vs 28.7 MB — [Benchmarks Game](https://benchmarksgame-team.pages.debian.net/benchmarksgame/fastest/ruby-python3.html)
- Laravel benchmark steady state at 50 RPS: Rails 119M vs Django 111M RAM, a 7% gap — [Laravel blog](https://laravel.com/blog/laravel-rust-benchmark)
- Rippling cut Django memory 70%+ fleet-wide, meaning its pre-fix Django workers ran far above need — [Rippling](https://www.rippling.com/blog/rippling-gunicorn-pre-fork-journey-memory-savings-and-cost-reduction)
- Celery docs: Python child processes keep a "high watermark" and do not return memory to the OS until they exit; `spawn` start method loses copy-on-write and uses more memory — [Celery optimizing guide](https://docs.celeryq.dev/en/main/userguide/optimizing.html)
- A Railway user saw about 3 GB idle because Celery prefork defaulted to concurrency 48 (48 Python processes) — [Railway station](https://station.railway.com/billing/usually-high-billing-for-worker-server-m-79d5f4ec) (single anecdote)
- A gevent Celery worker used about 139 MB vs about 378 MB for prefork with all modules loaded — [DEV Community](https://dev.to/davidbern/celery-63-ram-reduction-and-100x-concurrency-with-gevent-9g4)
- Zapier moved Celery to jemalloc to curb Python memory growth — [Zapier engineering](https://zapier.com/engineering/celery-python-jemalloc/)

### Inferences
- The Django advantage holds most clearly for sync Gunicorn workers with 1 thread each; background processing (Celery prefork vs Sidekiq threads) can flip the comparison, since Sidekiq runs many jobs per process and Celery prefork runs one per process.
- At low load (Laravel's 50 RPS) the two stacks used similar RAM; the gap widened under the ramp, consistent with Ruby's heap growing to a higher steady state under allocation pressure.

### Gaps
- No head-to-head Celery vs Sidekiq memory benchmark found.
- No data on Django async (ASGI/uvicorn) worker memory vs Puma threads.
