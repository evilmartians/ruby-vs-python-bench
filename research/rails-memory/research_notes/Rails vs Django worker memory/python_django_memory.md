# Why a Django gunicorn worker uses the memory it does (CPython 3.12 to 3.15, Django 5.x to 6.x)

Scope: default (GIL) CPython build on Linux/glibc unless noted. Researched December 26, 2026. Source code was read directly from CPython `main` (3.15/3.16-dev) and `3.12` branches, Django `main` (6.2 alpha) and gunicorn `master`. Object sizes were measured locally on CPython 3.14.5 (64-bit, macOS arm64; the object layouts are the same on 64-bit Linux, see Inferences).

## CPython memory management: refcounting, pymalloc, arenas, GC, immortal objects, mimalloc, and 3.13 to 3.15 changes

### Takeaway
CPython frees most objects the instant their refcount hits zero, packs every allocation of 512 bytes or less into 16 KiB pools inside 1 MiB mmap'd arenas (on 64-bit, since 3.10; the "256 KB arenas" figure is the pre-3.10 / 32-bit value), and sends everything larger to glibc `malloc`. An arena goes back to the OS only when every pool in it is empty. The biggest 2026 memory event was the incremental GC in 3.14.0 to 3.14.4, reverted in 3.14.5 and absent from 3.15 "due to a number of reports of significant memory pressure in production environments".

### Cited Findings
**pymalloc sizes (confirmed from source)**
- `SMALL_REQUEST_THRESHOLD 512`: requests up to 512 bytes go to pymalloc; `ALIGNMENT` is 16 bytes on 64-bit. — [CPython main, Include/internal/pycore_obmalloc.h](https://github.com/python/cpython/blob/main/Include/internal/pycore_obmalloc.h)
- On 64-bit platforms (`SIZEOF_VOID_P > 4`) CPython defines `USE_LARGE_ARENAS`, and with the radix tree (on by default) `USE_LARGE_POOLS`: `ARENA_BITS 20 /* 1 MiB */`, `POOL_BITS 14 /* 16 KiB */`. Without them: 256 KiB arenas and 4 KiB pools. So a 1 MiB arena holds 64 pools of 16 KiB. — [pycore_obmalloc.h (main)](https://github.com/python/cpython/blob/main/Include/internal/pycore_obmalloc.h); identical constants in [3.12 branch](https://github.com/python/cpython/blob/3.12/Include/internal/pycore_obmalloc.h)
- New on `main` (3.15 line): a `PYMALLOC_USE_HUGEPAGES` build option raises `ARENA_BITS` to 21 (2 MiB) and maps arenas with `MAP_HUGETLB` when the arena size is a multiple of the system huge page size, falling back to regular pages. The comment warns that a smaller arena on a huge page "silently allocates an entire huge page; the subsequent munmap with the smaller arena size then fails with EINVAL, leaking all of that memory". Arenas are annotated as `cpython:pymalloc:hugepage` in the memory map. — [Objects/obmalloc.c (main)](https://github.com/python/cpython/blob/main/Objects/obmalloc.c)
- "Arenas are allocated with mmap() on systems supporting anonymous memory mappings to reduce heap fragmentation." A large `malloc` "is usually an address range reservation ... So malloc'ing big blocks and not using them does not mean 'wasting memory'." — [pycore_obmalloc.h comments](https://github.com/python/cpython/blob/main/Include/internal/pycore_obmalloc.h)
- Official docs (3.15): pymalloc is "optimized for small objects (smaller or equal to 512 bytes) with a short lifetime. It uses memory mappings called 'arenas' with a fixed size of either 256 KiB on 32-bit platforms or 1 MiB on 64-bit platforms. It falls back to PyMem_RawMalloc() and PyMem_RawRealloc() for allocations larger than 512 bytes." `PYTHONMALLOC=malloc` disables it. — [Python 3.15 C-API: Memory Management](https://docs.python.org/3.15/c-api/memory.html)

**When memory goes back to the OS**
- Source comment: "Prior to Python 2.5, arenas were never free()'ed. Starting with Python 2.5, ..." arenas are freed when entirely empty; `usable_arenas` is kept sorted so allocation prefers the most-allocated arenas, "which gives the nearly empty arenas a chance to be returned to the system"; "Changed in Python 3.8: keeping usable_arenas sorted by number of free pools" was made cheaper (`nfp2lasta`). — [pycore_obmalloc.h (main)](https://github.com/python/cpython/blob/main/Include/internal/pycore_obmalloc.h)
- Allocations over 512 bytes (list item arrays, dict tables, large strings/bytes) go to glibc through `PyMem_RawMalloc`, so their return to the OS follows glibc rules (brk heap top trimming, mmap for large blocks). — [Python 3.15 C-API: Memory Management](https://docs.python.org/3.15/c-api/memory.html)

**Garbage collector**
- 3.14.0 to 3.14.4 shipped an incremental cycle GC ("maximum pause times are reduced by an order of magnitude or more for larger heaps"); "due to a number of reports of significant memory pressure in production environments, it has been reverted back to the generational GC from 3.13. This is the GC now used in Python 3.14.5 and later." — [What's New in Python 3.14](https://docs.python.org/3.14/whatsnew/3.14.html)
- 3.15 (released 9 October 2026) keeps the 3.13 generational GC: "This is the GC now used in Python 3.14.5 and later and Python 3.15." (gh-148726). — [What's New in Python 3.15](https://docs.python.org/3.15/whatsnew/3.15.html)
- Measured locally: `gc.get_threshold()` on CPython 3.14.5 returns `(2000, 10, 10)` (first-generation threshold 2000; historically 700). — local measurement, `python3.14 -c "import gc; print(gc.get_threshold())"`
- The GC only handles reference cycles; ordinary objects are freed by refcounting when the count reaches zero. `gc.freeze()` moves all tracked objects to a "permanent generation" ignored by future collections; the docs recommend disabling GC early in the parent, `gc.freeze()` right before `fork()`, and re-enabling in children so that avoiding "copy-on-write in child processes will maximize memory sharing". — [Python 3.15 gc docs](https://docs.python.org/3.15/library/gc.html)

**Immortal objects (PEP 683, 3.12)**
- All runtime-global objects become immortal: None, True, False, Ellipsis, NotImplemented, all static types, and static objects in `_PyRuntimeState.global_objects` (identifiers, small ints). Immortality uses a refcount with the top bits set and is checked by bitwise-and so old stable-ABI extensions cannot un-immortalize. — [PEP 683](https://peps.python.org/pep-0683/)
- PEP 683 names pre-fork users (Instagram, YouTube) and says refcount writes "drastically reduce the benefits" of fork-sharing, but "Object immortality is meant to be an internal-only feature"; marking all objects immortal at the end of runtime init is discussed only as a mitigation, and "none of this section is actually part of the proposal". — [PEP 683](https://peps.python.org/pep-0683/)
- Cost: PEP 683 gives inconsistent figures ("roughly 4% slower" naive in the abstract, "2% slowdown (3% with MSVC)" in the performance section, "~performance-neutral" after mitigations). — [PEP 683](https://peps.python.org/pep-0683/); Meta reported "a ~2 percent regression across every system" after register-allocation tuning. — [Meta Engineering, Aug 2023](https://engineering.fb.com/2023/08/15/developer-tools/immortal-objects-for-python-instagram-meta/)
- Measured locally on 3.14.5: `sys._is_immortal(None)` is True and `sys.getrefcount(None)` returns 3221225472. — local measurement

**Free-threaded build and mimalloc**
- "In the free-threaded build, mimalloc is the default" allocator; in the default build mimalloc is available but not the default. — [Python 3.15 C-API: Memory Management](https://docs.python.org/3.15/c-api/memory.html); source: "Py_GIL_DISABLED requires using mimalloc for 'mem' and 'obj' domains." — [Objects/obmalloc.c](https://github.com/python/cpython/blob/main/Objects/obmalloc.c)
- PEP 779: "free-threaded Python currently sees about 15-20% higher memory use (geometric mean, as measured by pyperformance)"; proposed Phase II target 20%; single-thread slowdown "around 10% (except on macOS, where it's more like 3%)". — [PEP 779](https://peps.python.org/pep-0779/)
- 3.14: single-threaded penalty in free-threaded mode "now roughly 5-10%". — [What's New in Python 3.14](https://docs.python.org/3.14/whatsnew/3.14.html)
- `PyUnstable_Object_EnableDeferredRefcount()` (3.14) and `PyUnstable_IsImmortal()` are listed as APIs addressing refcount writes; a general immortalization setter is in progress (gh-143300). — [discuss.python.org, "seal pages" thread, June 2026](https://discuss.python.org/t/add-a-seal-pages-flag-to-gc-freeze-to-finish-the-copy-on-write-story/107961)

**Other 3.14/3.15 changes touching memory**
- Tail-calling interpreter (3.14): opt-in (`--with-tail-call-interp`), Clang 19+ on x86-64/AArch64, "3-5% faster" geometric mean on pyperformance; no memory figure given. — [What's New in Python 3.14](https://docs.python.org/3.14/whatsnew/3.14.html)
- 3.15: `lazy import` (PEP 810) creates "a lightweight proxy object" and loads the module on first use; controllable globally with `-X lazy_imports` / `PYTHON_LAZY_IMPORTS`. No memory figures given. — [What's New in Python 3.15](https://docs.python.org/3.15/whatsnew/3.15.html)
- 3.15: `__dict__` and `__weakref__` descriptors "now use a single descriptor instance per interpreter, shared across all types" (gh-135228); `__slots__` allowed for tuple subclasses including namedtuples; `bytearray.take_bytes()` avoids a copy. — [What's New in Python 3.15](https://docs.python.org/3.15/whatsnew/3.15.html)
- 3.15: frame pointers on by default (PEP 831). — [What's New in Python 3.15](https://docs.python.org/3.15/whatsnew/3.15.html)

**Object sizes (measured, `sys.getsizeof`, CPython 3.14.5, 64-bit)**
- `object()` 16 B; `int 1` 28 B; `int 2**62` 36 B; `float` 24 B; `''` 41 B; `'a'` 42 B; `()` 48 B; 3-tuple 72 B; `[]` 56 B; `{}` 64 B; 3-key dict 184 B; plain class instance with 3 attributes 48 B (attributes stored inline, no separate dict until `__dict__` is requested); the same instance's materialized `__dict__` 296 B; `__slots__` instance with 3 slots 56 B; function 168 B; code object 216 B. — local measurement on `3.14.5 (main, May 10 2026) [Clang 17]`

### Inferences
- The task's premise "256 KB arenas since 3.10" is wrong: 3.10 is where arenas grew from 256 KiB to 1 MiB and pools from 4 KiB to 16 KiB on 64-bit (the radix tree that permits large pools arrived then). The 3.12 and main sources agree on 1 MiB / 16 KiB.
- Refcounting plus "free only fully empty arenas" means steady-state Python RSS tracks the live heap closely for request-scoped garbage (freed immediately, slots reused in the same pools), but a transient spike of many small objects can pin arenas if a few long-lived objects end up scattered across them. That high-water behavior is the Python analog of Ruby heap pages that cannot be freed while one slot is live.
- Since `sys.getsizeof` counts the GC pre-header for tracked objects and the object struct sizes are pointer-size dependent only, the numbers above should match 64-bit Linux glibc builds; not separately verified on Linux.
- A Python instance with inline values (48 B for 3 attributes) is in the same range as a Ruby object slot (40 B RVALUE, larger with variable-width allocation), so per-object overhead is not where the two runtimes differ much; differences come from loaded code and allocator behavior.
- For comparisons run on 3.14.0 to 3.14.4, memory may be inflated by the incremental GC; a fair benchmark uses 3.14.5+ or 3.15.

### Gaps
- No quantified memory figure for the experimental JIT (off by default in 3.13 to 3.15 builds); the 3.15 What's New Optimizations section, where JIT details live, was truncated in my fetch.
- Did not confirm whether interned strings are immortal in 3.12 vs mortal again in 3.13+, which affects how many module-level strings stay CoW-clean after fork.
- Did not find whether the 2000 GC threshold dates from 3.13 or from the 3.14 incremental-GC work; only measured it on 3.14.5.

## Loaded code footprint: what `import django` and `django.setup()` cost

### Takeaway
`import django` itself costs almost nothing; memory comes from `django.setup()` (importing every installed app's models, admin, etc.) and from resolving the URLconf, which imports every view module and its dependencies. A stock project is about 26 MB per worker; a large real app measured 12 MB bare, 181 MB after `django.setup()`, 343 MB after URLconf resolution.

### Cited Findings
- Fresh worker staged RSS in a large Django app (UrbanLens, gevent, measured September 2026): bare interpreter 12 MB; `import django` 12 MB; `django.setup()` 181 MB; URLconf resolved 343 MB; reverse dict populated 348 MB. "Resolving 31 root patterns imports every view and its dependencies." Heavy geo libraries are lazy-loaded: pyarrow +27 MB, pandas +47 MB, geopandas +18 MB, GDAL +43 MB when first used. — [UrbanLens issue #277, Oct 7, 2026](https://github.com/UrbanLens/UrbanLens/issues/277)
- Stock `django-admin startproject` on Python 3.12 / Django 5.1, gunicorn, warmed with 30 requests, `docker stats` container memory (measured 23 Aug 2026): 1 worker 47.97 MB, 2 workers 73.51 MB, 3 workers 99.87 MB, 4 workers 128.1 MB; uvicorn single process 37.53 MB. Authors' fit: "roughly 21MB of master process plus about 26MB per worker"; "a production app will use substantially more than 48MB per worker". — [Findstack, Best Django Hosting (Dec 2026)](https://findstack.com/resources/best-django-hosting)
- 3.15's `lazy import` / `-X lazy_imports=all` defers module loading until first attribute use. — [What's New in Python 3.15](https://docs.python.org/3.15/whatsnew/3.15.html)

### Inferences
- `docker stats` memory includes page cache and counts each worker's shared pages once per container, so the Findstack per-worker delta (about 26 MB) is closer to USS/PSS than to per-process RSS; it sits between the caller's 57 MB RSS and 41 MB PSS for a small blog app on 3.15, which fits a blog app importing a few more apps than the stock project.
- The 12 MB to 181 MB jump in UrbanLens is dominated by third-party packages installed as Django apps, so a fair Rails comparison should load comparable functionality (admin, auth, ORM, templates) in both stacks rather than compare framework cores.
- `.pyc` caching saves compile time, not memory: code objects are unmarshalled into heap objects (216 B per small code object measured above, plus bytecode, constants and names), so loaded code lives in private, refcounted heap memory. That is why a preloaded parent's code still drifts toward private pages in children (next section).

### Gaps
- I did not find a published `python -X importtime` breakdown or module count for `django.setup()` on Django 5.x/6.x; the caller can measure `len(sys.modules)` before and after `django.setup()` directly.
- No source gave per-code-object totals (bytes of code objects per module) for Django.

## gunicorn worker models, threads, preload and copy-on-write

### Takeaway
A sync worker runs one thread and one request at a time; asking for `--threads >1` silently switches to gthread. `--preload` loads the app in the master so workers start sharing its pages, but CPython writes to object headers on every refcount change and GC pass, so shared pages turn private as workers run. `gc.freeze()` (3.7) removes the GC part; immortal objects (3.12) remove it only for runtime-global objects, and the remaining sources (refcounts on ordinary objects, pymalloc reusing free slots in shared pools) are still open in 2026.

### Cited Findings
- gunicorn `threads`: "A positive integer generally in the 2-4 x $(NUM_CORES) range ... If it is not defined, the default is 1. This setting only affects the Gthread worker type ... If you try to use the sync worker type and set the threads setting to more than 1, the gthread worker type will be used instead." — [gunicorn config.py (master)](https://github.com/benoitc/gunicorn/blob/master/gunicorn/config.py)
- gunicorn `preload_app` (`--preload`, default False): "Load application code before the worker processes are forked. By preloading an application you can save some RAM resources as well as speed up server boot times." — [gunicorn config.py (master)](https://github.com/benoitc/gunicorn/blob/master/gunicorn/config.py)
- Instagram (Django on a pre-fork server) found shared memory per worker fell from about 250 MB to about 140 MB within seconds of workers starting, attributed to refcount and GC writes to object headers; this is from the pre-`gc.freeze` "Dismissing Python Garbage Collection" experiments (historical, Python 2/early 3 era). — [Instagram Engineering, "Dismissing Python Garbage Collection at Instagram"](https://instagram-engineering.com/dismissing-python-garbage-collection-at-instagram-4dca40b29172) (figures via search summary; the page did not load for me, see Gaps)
- `gc.freeze()` originated in Instagram's "Copy-on-write friendly Python garbage collection" work and was added to CPython 3.7 (bpo-31558, "gc.freeze() - an API to mark objects as uncollectable"). — [Instagram Engineering](https://instagram-engineering.com/copy-on-write-friendly-python-garbage-collection-ad6ed5233ddf); [bpo-31558](https://bugs.python.org/issue31558)
- Meta: refcounting and GC "modify object metadata on every read and GC cycle", causing copy-on-write even for effectively immutable objects; immortal objects let Instagram "greatly reduce private memory". No numbers published. — [Meta Engineering, Aug 2023](https://engineering.fb.com/2023/08/15/developer-tools/immortal-objects-for-python-instagram-meta/)
- June 2026 proposal to extend `gc.freeze()` lists three CoW sources: GC header writes ("solved by gc.freeze()"), refcount writes ("addressed" by PEP 683, `PyUnstable_Object_EnableDeferredRefcount()` in 3.14, `PyUnstable_IsImmortal()`, and an in-progress setter gh-143300), and allocator reuse of free blocks in partially filled pools ("currently unaddressed"). A draft PR (#164451) exists; no MB figures and no core-developer response as of Dec 23, 2026. — [discuss.python.org, "seal pages" flag for gc.freeze](https://discuss.python.org/t/add-a-seal-pages-flag-to-gc-freeze-to-finish-the-copy-on-write-story/107961)
- A separate thread argues `gc.freeze()` "is pointless and the documentation misleading". — [discuss.python.org](https://discuss.python.org/t/it-seems-to-me-that-gc-freeze-is-pointless-and-the-documentation-misleading/71775) (title only; not read in full)
- A Django worker with admin enabled shows 96 MB RSS against 58 MB PSS; recommendation to budget with PSS from `/proc/<pid>/smaps_rollup`. — reported in search results attributed to a benchmark write-up; original page not verified (see Gaps)

### Inferences
- In the default build, every Python-level read of an ordinary object (attribute lookup on a module, calling a function) increments and decrements its refcount, which dirties the 4 KiB page holding it. So the CoW benefit of `--preload` decays as a worker exercises code paths, and PSS after warm-up is the honest metric. The caller's 57 MB RSS / 41 MB PSS gap (about 16 MB shared) is consistent with this partial sharing.
- Ruby (since 2.0's bitmap marking, and with refcount-free objects) does not write to object headers on read, so Ruby preloaded workers keep more pages shared at steady state; this is a structural difference to mention when comparing PSS.
- A sync worker runs only its main thread for Python work. glibc creates secondary malloc arenas per thread on demand, so a single-threaded sync worker should allocate from the main (brk) arena only; gthread workers with N threads can create up to N extra arenas (cap 8 x cores on 64-bit). Not measured here.

### Gaps
- Instagram's two posts did not load (timeouts on instagram-engineering.com, 403 on medium.com); the 250 MB to 140 MB figure is from a search-result summary of the post, so the writer should cite it as "reported" and treat it as historical.
- The 96 MB RSS / 58 MB PSS Django-admin figure came from a search summary without a verified primary page.
- No published measurement found of how much `gc.freeze()` plus 3.12 immortal objects improve PSS for a Django gunicorn worker on 3.12+.

## Django-specific growth: templates, ORM, DEBUG query log, connections, and published per-worker numbers

### Takeaway
Modern Django bounds the classic leaks: the template engine caches compiled templates per process (bounded by template count), and the DEBUG query log is a `deque(maxlen=9000)` reset at the start of every request. Real growth comes from per-request peaks (large querysets and responses) that the allocator keeps as a high-water mark, multiplied by concurrency in gthread/gevent workers.

### Cited Findings
- `BaseDatabaseWrapper.queries_limit = 9000`; `self.queries_log = deque(maxlen=self.queries_limit)`, with a warning when the limit is reached. — [Django main, db/backends/base/base.py](https://github.com/django/django/blob/main/django/db/backends/base/base.py)
- `signals.request_started.connect(reset_queries)`; `close_old_connections` runs on `request_started` and `request_finished`. — [Django main, db/__init__.py](https://github.com/django/django/blob/main/django/db/__init__.py)
- "`connection.queries` is only available if `DEBUG` is `True`" and records every statement. — [Django 6.0 FAQ: Databases and models](https://docs.djangoproject.com/en/6.0/faq/models/)
- Template `Engine`: when `loaders` is not set, Django wraps filesystem (and app_directories) loaders in `django.template.loaders.cached.Loader` unconditionally (no DEBUG check in the default). — [Django main, template/engine.py](https://github.com/django/django/blob/main/django/template/engine.py)
- Django `main` is version 6.2 alpha as of this research. — [django/__init__.py](https://github.com/django/django/blob/main/django/__init__.py)
- High-water mark under concurrency (UrbanLens, Oct 2026): pool of workers 1,103 MB fresh; 1,277 MB after 5 sequential heavy POSTs; plateau 1,300 MB after 10 and 15; 1,910 MB after 24 concurrent POSTs, and the extra 610 MB "stayed after requests finished". The allocator "does not return it to the OS, so the pool's footprint is a high-water mark of concurrency, permanently." Production config: gthread, 4 threads, `WEB_CONCURRENCY=2`, 1 Gi limit. — [UrbanLens issue #277](https://github.com/UrbanLens/UrbanLens/issues/277)
- VariantGrid: about 345 MB RSS x 8 sync workers ≈ 2.7 GB measured. — [SACGF/variantgrid issue #1786](https://github.com/SACGF/variantgrid/issues/1786) (from search summary)

### Inferences
- The "DEBUG=True leaks memory" folklore is historical: with a 9000-entry cap reset per request, the log cannot grow without bound inside a gunicorn request cycle. It still grows in long-running management commands or Celery tasks that never fire `request_started` (up to 9000 entries per connection).
- QuerySet result caching is per QuerySet object, so it is request-scoped and freed by refcounting when the request's objects die; the lasting cost is the allocator high-water mark from the largest result set, which matches the UrbanLens sequential plateau.
- Under gthread with 4 threads, four concurrent large responses need four live copies at once, and glibc's per-thread arenas make that peak sticky. A sync worker's peak is one request's peak.

### Gaps
- No primary measurement found comparing DTL vs Jinja2 memory per worker on current versions.
- No published per-worker memory for a Django ASGI (async views) deployment on 5.x/6.x; Findstack's uvicorn 37.53 MB single-process figure is not like-for-like.

## glibc malloc, fragmentation, MALLOC_ARENA_MAX and jemalloc for Python

### Takeaway
Python uses glibc only for allocations over 512 bytes and for pymalloc's arenas (via mmap), so glibc fragmentation matters for large buffers and threaded workers. MALLOC_ARENA_MAX and jemalloc help threaded Python services in some reports and not in others; evidence is anecdotal and workload-dependent.

### Cited Findings
- pymalloc falls back to `PyMem_RawMalloc()` (glibc `malloc`) above 512 bytes; arenas themselves are mmap'd. — [Python 3.15 C-API: Memory Management](https://docs.python.org/3.15/c-api/memory.html); [pycore_obmalloc.h](https://github.com/python/cpython/blob/main/Include/internal/pycore_obmalloc.h)
- Heroku: glibc's default arena count can reach 8 x cores on 64-bit; setting `MALLOC_ARENA_MAX` to 2 or 1 uses fewer pools and potentially less memory at some performance cost. — [Heroku Dev Center, Tuning glibc memory behavior](https://devcenter.heroku.com/articles/tuning-glibc-memory-behavior)
- A 2025/2026 discuss.python.org report: memory growth with `concurrent.futures.ThreadPoolExecutor` under glibc, "possibly not with jemalloc". — [discuss.python.org](https://discuss.python.org/t/memory-leak-when-using-concurrent-futures-threadpoolexecutor-with-glibc-but-possibly-not-with-jemalloc/108311) (title/summary only)
- bpo-33444 (2018): high memory on copy in a different thread; core-dev comments note `MALLOC_ARENA_MAX=1` cut memory significantly in the example, with a performance cost. — [python-bugs-list, issue33444](https://mail.python.org/pipermail/python-bugs-list/2018-May/366260.html) (historical; summary)
- bpo-11849 (historical): "glibc allocator doesn't release all free()ed memory". — [python-bugs-list, issue11849](https://mail.python.org/pipermail/python-bugs-list/2018-January/357452.html)
- A FinBox write-up describes fixing memory retention in a gunicorn multi-worker Python service with jemalloc via `LD_PRELOAD`. — [FinBox blog](https://www.finbox.in/blog/beyond-python-heap-fixing-memory-retention-with-jemalloc) (summary only)

### Inferences
- For a sync worker (one thread), MALLOC_ARENA_MAX has little to act on; it matters for gthread workers and for any C extension that spawns threads. This differs from Puma-on-Rails, where threads are the default and MALLOC_ARENA_MAX=2 / jemalloc are common advice; a fair comparison should state the thread count on both sides.
- Because most Python objects are 512 bytes or smaller and live in pymalloc arenas, swapping glibc for jemalloc changes less of a Python process's heap than it does for Ruby, where the object heap pages and all `xmalloc` buffers go through the system allocator.

### Gaps
- No controlled benchmark found of glibc vs jemalloc vs mimalloc (`PYTHONMALLOC=mimalloc` in the default build) RSS for a Django gunicorn worker on 3.12+.

## Published per-worker numbers: Django vs Flask vs FastAPI

### Takeaway
Published figures range from about 26 MB per worker for a stock Django project to 345 to 350 MB for large real apps; I found no rigorous, current, like-for-like Django vs Flask vs FastAPI per-worker memory study.

### Cited Findings
- Stock Django 5.1 / Python 3.12: about 21 MB master + 26 MB per gunicorn worker (container memory); uvicorn single process 37.53 MB. — [Findstack (Dec 2026)](https://findstack.com/resources/best-django-hosting)
- Large Django app: 347 MB fresh per worker. — [UrbanLens #277](https://github.com/UrbanLens/UrbanLens/issues/277)
- Mid-size Django app: about 345 MB per sync worker. — [variantgrid #1786](https://github.com/SACGF/variantgrid/issues/1786)
- Free-threaded CPython adds about 15-20% memory (pyperformance geomean), relevant if a comparison uses the `t` build. — [PEP 779](https://peps.python.org/pep-0779/)

### Inferences
- The caller's own figure (57 MB RSS / 41 MB PSS, small blog app, 3.15) sits just above the stock-project floor and well below large apps, which is plausible given the staged measurements above.

### Gaps
- Search turned up several hosting-guide pages with "100-200 MB" or "50-150 MB" per-worker rules of thumb (e.g. ssdnodes, codelessgenie); they cite no measurements and read as SEO content, so I left them out.
- No primary Flask or FastAPI per-worker RSS/PSS figures on 3.12+ found.
