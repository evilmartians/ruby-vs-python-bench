# Where Ruby beats CPython in published benchmarks, and how to make our suite fair to both

Lane: published evidence and the strategy. Written December 22, 2026. No timing in this note comes
from our own runs today; every number is either a published one (linked) or read from `results/`
files written on December 21. The draft workloads are verified for matching checksums only.

## Bottom line

1. **Every recent published cross-language suite has YJIT Ruby ahead of CPython on code the
   language itself executes.** kostya/benchmarks (November 2026, Ruby 4.0.10 against CPython
   3.14.10) has Ruby ahead on all five tests it runs on both. plb2 (Ruby 3.3 against CPython 3.11)
   has Ruby ahead on all four. Our own AWFY run has Ruby master ahead on 13 of 14.
2. **Python wins where a C library carries the work.** GMP big integers, PCRE2 regexes, C hashing of
   string keys, `bytes.translate`, C-implemented `csv`, ISO date parsing, and in our suite the
   regex, `gsub`, HMAC and aggregation paths. The Benchmarks Game splits 5 to 5 on exactly this
   line, and Python's two largest wins there call GMP and PCRE2 through FFI.
3. **Our web suite leans toward that second category.** Five of its eight workloads (Router,
   TextProcessing, SessionSign, ReportAggregate, RequestParse) spend most of their time in C regex,
   OpenSSL, or C collection builtins. That reflects the suite's composition, not web apps in
   general: Shopify measures YJIT making railsbench 2.2x faster than the interpreter, which means
   a real Rails request spends most of its time running Ruby code, not C.
4. **To cover the stages of a request the suite now skips, I drafted nine workloads in both
   languages**, with checksums verified on six interpreter configs. Seven are shapes where Ruby
   should lead (serializers, query building, authorization policies, checkout pricing, view
   components, form validation, tree routing). Two are shapes where Python should lead (CSV
   import, webhook key conversion), kept so the suite isn't cherry-picked. The measurement agent
   still has to time them.
5. **Ruby 4.1.0 is not released as of today.** ruby-lang.org lists
   [4.1.0-preview2 on December 8, 2026](https://www.ruby-lang.org/en/news/) and 4.0.10 on November 18.
   3.3.0, 3.4.0 and 4.0.0 all shipped on December 25 ([4.0.0 announcement](https://www.ruby-lang.org/en/news/2025/12/25/ruby-4-0-0-released/)),
   so December 25, 2026 is likely, but nothing official confirms it.

## Published evidence, by source

### kostya/benchmarks (updated 2026-11-26)

Source: [github.com/kostya/benchmarks](https://github.com/kostya/benchmarks), README dated
"UPDATE: 2026-11-26". Versions: Ruby 4.0.10 (the "--jit" column, which is YJIT), TruffleRuby 40.0.0,
JRuby 10.1.3.0, CPython 3.14.10, PyPy 8.0.1 (Python 3.12.15). Linux in Docker on Intel. Seconds,
median.

| Test | Ruby --jit | Ruby (interp.) | CPython | PyPy | TruffleRuby |
|---|---|---|---|---|---|
| Brainfuck bench.b | 15.72 | 67.59 | 52.76 | 9.25 | 4.98 |
| Base64 | 1.64 | 1.83 | 3.25 | 3.39 | 8.55 |
| Json | 0.453 | 0.471 | 0.882 | 0.565 | 2.27 |
| Matmul (pure loops) | 129.5 | 202.0 | 134.0 | 3.26 | 16.0 |
| Primes | 1.10 | 1.73 | 1.84 | 0.607 | 0.715 |

Ruby with YJIT is faster than CPython on all five, by 1.03x (matmul) to 3.4x (brainfuck). Even
interpreted Ruby beats CPython on base64 and json. The Json row is ruby/json 2.x after Jean
Boussier's 2024-25 optimization series ([part 1](https://byroot.github.io/ruby/json/2024/12/15/optimizing-ruby-json-part-1.html),
[part 7](https://byroot.github.io/ruby/json/2025/01/14/optimizing-ruby-json-part-7.html)); that is
also why our `JsonApi` goes to Ruby. PyPy beats YJIT on brainfuck, matmul and primes, and TruffleRuby
beats PyPy on brainfuck only.

### Benchmarks Game, Ruby vs Python 3 (measured December 2024)

Source: [benchmarksgame-team.pages.debian.net, fastest/ruby-python3](https://benchmarksgame-team.pages.debian.net/benchmarksgame/fastest/ruby-python3.html).
Versions on the page: ruby 3.4.0dev (2024-12-25 master) +YJIT, Python 3.13.0. Elapsed seconds of the
fastest program in each language.

| Test | Ruby | Python | Faster |
|---|---|---|---|
| fannkuch-redux | 154.3 | 311.2 | Ruby 2.0x |
| n-body | 166.7 | 372.4 | Ruby 2.2x |
| spectral-norm | 56.5 | 90.4 | Ruby 1.6x |
| mandelbrot | 143.1 | 182.9 | Ruby 1.3x |
| binary-trees | 18.9 | 33.4 | Ruby 1.8x |
| fasta | 34.2 | 28.0 | Python 1.2x |
| k-nucleotide | 87.6 | 46.6 | Python 1.9x |
| reverse-complement | 6.0 | 4.2 | Python 1.4x |
| pidigits | 17.9 | 1.35* | Python 13x |
| regex-redux | 12.4 | 1.41* | Python 8.8x |

The site marks the two starred Python programs for "naked ffi": they call GMP and PCRE2 through
ctypes. The page has not been remeasured since Ruby 3.4.0dev; our `benchmarksgame/` suite reruns
these programs on today's builds. The README notes an open regression: Ruby master pidigits takes
11.1 s against 6.3 s on 4.0.5.

### plb2 (attractivechaos, 2024)

Source: [github.com/attractivechaos/plb2](https://github.com/attractivechaos/plb2). Ruby 3.3.0 with
YJIT against CPython 3.11.7, seconds: nqueen 87.5 vs 160.0, matmul 65.0 vs 117.8, sudoku 17.5 vs
52.9, bedcov 37.1 vs 42.8. Ruby is ahead on all four. In the same table PyPy 7.3.14 (6.9, 4.9, 8.8,
6.3), GraalPy 23.1.1 and TruffleRuby 23.1.1 (6.5, 4.1, 4.1, 5.2) are an order of magnitude faster
than either. The data is older than Python 3.12 and Ruby 3.4.

### hanabi1224 programming-language-benchmarks (generated 2025-08-01)

Source: [programming-language-benchmarks.vercel.app/ruby-vs-python](https://programming-language-benchmarks.vercel.app/ruby-vs-python).
The comparison page lists the fastest runtime per language, so the Python side is usually PyPy
3.11 or Pyston, not CPython. Even so, Ruby 3.4.5 with YJIT beat the fastest Python on
coro-prime-sieve (input 1000) and fasta (both inputs), and TruffleRuby beat the fastest Python on
nbody (5,000,000) and spectral-norm (2000). PyPy won lru, merkletrees, binarytrees and nsieve.
This site doesn't separate CPython from the rest, so cite it only for the alternative-implementation
comparison.

### TechEmpower Framework Benchmarks, Round 23

Source: raw results file [round23/ph.json](https://www.techempower.com/benchmarks/results/round23/ph.json)
(run "Continuous Benchmarking Run 2025-01-30", commit `523534b`), announced on the
[TechEmpower blog](https://www.techempower.com/blog/tag/round-23/) in early 2025. It is the latest
round; I found no Round 24. Requests per second = best concurrency level's total / 15 s (this
reproduces the published Rails Fortunes figure of 42,546 quoted by
[this summary](https://dev.to/tuananhpham/popular-backend-frameworks-performance-benchmark-1bkh)).
"Queries" and "updates" are at 20 per request.

| Test | Rails (full ORM) | Django (full ORM) | Roda + Sequel (ORM) | FastAPI (raw asyncpg) | FastAPI + ORM (gunicorn) |
|---|---|---|---|---|---|
| JSON | 203,338 | 167,280 | 1,205,367 (iodine) | 354,899 | n/a |
| Single query | 63,046 | 41,193 | 192,819 | 163,894 | 40,034 |
| 20 queries | 9,567 | 3,604 | 27,858 | 37,254 | 4,932 |
| Fortunes | 42,546 | 31,793 | 134,121 | 109,167 | 37,798 |
| 20 updates | 8,537 | 1,161 | 23,140 | 13,298 | 1,439 |

Rails leads Django on every test, and Roda with a full ORM leads FastAPI with raw SQL on four of
five. **Caveats that cut toward Ruby:** the Dockerfiles at that commit run Ruby 3.4 with YJIT, but
FastAPI on `python:3.11` and Django on `python:3.9`. A rerun with current Python would narrow the
gap. TFB also measures servers, drivers and connection pools as much as the language.

### Ruby's own trackers and Shopify posts (2026)

- [speed.ruby-lang.org](https://speed.ruby-lang.org/) (2026-09-20, x86): YJIT 4.1.0dev is 99.2%
  faster than the 4.1.0dev interpreter on the headline geomean, and 120.1% faster on railsbench.
  It has no CPython comparison.
- [ZJIT is now as fast as YJIT](https://railsatscale.com/2026-10-09-zjit-is-now-as-fast-as-yjit/)
  (Rails at Scale, 2026-10-09): ZJIT matches or beats YJIT in Shopify's storefront renderer, using
  101 MiB of JIT memory against YJIT's 125 MiB. Weak spots it names: floating point (not optimized
  yet), complex calling conventions, exception handlers. That matches our AWFY Mandelbrot, the
  one AWFY test Ruby loses.
- [Ruby 4.1 is the most memory-efficient Ruby](https://railsatscale.com/2026-12-19-ruby-4-1-is-the-most-memory-efficient-version-of-ruby/)
  (2026-12-19): railsbench uses 18.4 MB less than on 4.0, through 12 GC slot sizes instead of 5,
  smaller small hashes (64 instead of 160 bytes for 0 to 2 entries), packed iseqs, and JIT counters
  that stop touching pages after compilation, so forked workers keep sharing them.
- Earlier ZJIT posts that explain which shapes it speeds up: [load/store elimination on objects](https://railsatscale.com/2026-03-18-how-zjit-removes-redundant-object-loads-and-stores/),
  the [inliner](https://railsatscale.com/2026-07-28-the-inliner-is-yielding-benefits/), [GC allocation fast path inlined](https://railsatscale.com/2026-09-01-zjit-gc-fastpath/).
  Takashi Kokubun's RubyKaigi 2026 talk is [Lightning-Fast Method Calls with Ruby 4.1 ZJIT](https://speakerdeck.com/k0kubun/rubykaigi-2026).
- Paper: Chevalier-Boisvert et al., [Evaluating YJIT's Performance in a Production Context](https://2023.splashcon.org/details/mplr-2023-papers/7/Evaluating-YJIT-s-Performance-in-a-Production-Context-A-Pragmatic-Approach),
  MPLR 2023. Ruby only; no CPython comparison exists in the YJIT or ZJIT literature that I found.

### CPython's JIT

The [3.15 JIT post on blog.python.org](https://blog.python.org/2026/03/jit-on-track/) and the
[3.15 JIT benchmarks thread](https://discuss.python.org/t/python-3-15-jit-benchmarks/105678) put
the JIT at a few percent geomean over the PGO interpreter (3 to 4% in the What's New wording, 8 to
13% in community runs depending on platform and baseline), with single benchmarks from a 20%
slowdown to over 2x faster. In other words CPython's speed still comes from its interpreter and C
builtins, not from compiling Python code. That is why the gap between the two widens on pure
language code (AWFY 2 to 7x) and closes or flips where Python calls into C.

### Alternative and experimental implementations

- **Spinel** ([matz/spinel](https://github.com/matz/spinel), shown at RubyKaigi 2026,
  [The Register](https://www.theregister.com/devops/2026/05/06/ruby-inventor-matz-working-on-native-compiler-with-ai-help/5230532)):
  an ahead-of-time compiler from a Ruby subset to C. Its README claims about 9.6x the speed of Ruby
  4.0.9 with YJIT, geomean over 28 benchmarks. It has no `eval` and no dynamic metaprogramming, and
  it can't use C extensions' fast paths. Its fair Python counterparts are subset AOT compilers:
  Codon, mypyc, Cython in pure-Python mode, or Nuitka. Never put it against CPython unlabelled.
- **ZRuby** (Aaron Patterson, Zig, Prism parser, MMTk GC): runs a large subset of Ruby 4.1, and its
  own docs say it is currently slower than CRuby ([summary](https://zeli.app/story/50906148)).
  Not a candidate for winning anything yet.
- **TruffleRuby** 40.0.0: faster than PyPy on brainfuck in kostya, slower on matmul, primes and
  json. Counterparts: PyPy and GraalPy. Report it as its own config.

## Which workload shapes go which way

**Shapes where Ruby wins, and why:**
- **Method dispatch and small-object allocation in Ruby code.** YJIT and ZJIT compile method
  calls, inline-cache instance variables by object shape, and inline small methods. CPython 3.16
  specializes bytecodes but doesn't compile across calls. Examples: AWFY Richards (6.9x), Bounce,
  Towers, Permute, List (all over 5x in `results/awfy.json`), binary-trees, our OrmHydrate (86 ms
  against 171 ms).
- **Integer loops and arithmetic.** fannkuch, n-body, spectral-norm, nqueen, primes, sieve.
- **Building strings by interpolation into one mutable buffer.** Our HtmlRender, kostya base64.
  Ruby strings are mutable, so `<<` appends in place; Python builds a list and joins it.
- **JSON** since ruby/json 2.10: kostya Json, our JsonApi, AWFY Json (a parser written in Ruby,
  2x).

**Shapes where Python wins, and why:**
- **Regex-heavy code.** Python's `re` has a fast C path and allocates nothing for a failed
  match. Each Onigmo match in Ruby allocates a `MatchData` and copies strings for `gsub`. regex-redux
  (with PCRE2 through FFI), our Router and TextProcessing.
- **Hash-of-strings counting.** k-nucleotide: Python slices `bytes` and counts in a C dict loop.
- **Bulk byte transforms.** reverse-complement uses `bytes.translate` / `str.maketrans`.
- **Big integers.** pidigits uses GMP directly; Ruby's Bignum is slower and master has a
  regression.
- **Per-call setup cost in C bindings.** Our SessionSign: `OpenSSL::HMAC` builds a fresh OpenSSL 3
  context for each signature. Python's `hmac` keeps less state per call and can use HACL*.
- **Collapsing a loop into one C builtin.** `sum(generator)`, `sorted(key=)`, `Counter`,
  `str.join`, `dict(zip())`. This is most of ReportAggregate. Ruby's equivalents (`sum` with a
  block, `sort_by` with array keys) run a block per element and allocate the key arrays.
- **Parsers that are C in Python and Ruby in Ruby.** `csv` (C in CPython; the csv gem is Ruby
  code over StringScanner), `datetime.fromisoformat` against Ruby's general `Time.new(string)`.

## Proposed new workloads

**Picked by request stage, not by expected winner.** I listed the stages a request goes through
in a typical startup CRUD app (Rails, Django, FastAPI) and gave each stage one workload. The
current suite already covers routing (Router), parsing (RequestParse), sessions (SessionSign),
hydration (OrmHydrate), encoding (JsonApi), templates (HtmlRender), content (TextProcessing) and
reports (ReportAggregate). Stages it was missing: authorization, params and validation, query
building, business rules, object-to-JSON serialization, component views, imports, inbound
webhooks, and the other router design. The expected winner for each is a prediction from the
shapes above. Only the measurement run settles it.

All drafts are in `research/new-workloads/`:
- `ruby/new_workloads.rb` reopens `Workloads` from `web/ruby/workloads.rb` (reusing `Rng`, `mix`,
  `sentence` and the word lists; nothing defined there is changed).
- `python/new_workloads.py` imports the same helpers from `web/python/workloads.py`.
- `ruby/harness.rb` and `python/harness.py` take the same arguments as the web harnesses and print
  the same output (`NAME [iterations] [inner]`).
- `check.sh` runs each workload once on Ruby master (interpreter, YJIT, ZJIT), Ruby 4.0.5 YJIT and
  CPython main (JIT off and on). It prints OK only when all six checksums agree. It reports no times.

Checksums (all six configs agree; also checked on `python-main-ft` for Policy and CsvImport):

| # | Workload | Request stage, and the library it mirrors | Checksum | Expected |
|---|---|---|---|---|
| 9 | Serializer | Objects to nested hashes with computed and conditional fields, then JSON (ActiveModel::Serializers, Blueprinter; DRF serializers, hand-written `to_dict`) | 11962292 | Ruby |
| 10 | QueryBuilder | Immutable chainable scope to SQL plus binds, with a count query (ActiveRecord relation; SQLAlchemy Core, Django QuerySet) | 4030797036 | Ruby |
| 11 | Policy | Look up a record's policy class, build it, call the action predicate (Pundit; django-rules, Oso-style) | 2936395093 | Ruby |
| 12 | Checkout | Cart subtotal, polymorphic promotion rules, shipping, sales tax in integer cents | 3948728383 | Ruby |
| 13 | ComponentRender | Build a tree of component objects per request, each writes into one buffer (ViewComponent, Phlex; htpy, JinjaX) | 874463719 | Ruby |
| 14 | FormValidate | Strong params, type coercion, validations, full error messages (ActiveModel; Django forms, Pydantic-style) | 2069386509 | Ruby, narrowly: `strip`, `downcase` and one regex are C in both |
| 15 | CsvImport | Parse an uploaded CSV with headers, cast, tally (`CSV.parse(headers: true)`; `csv.DictReader`) | 476906564 | Python, by a lot |
| 16 | TreeRouter | Router's own routes and paths, matched through a segment tree (Rails Journey, Roda, hanami-router; Litestar, Falcon) | 3339975284 | Ruby |
| 17 | WebhookIngest | Parse a camelCase JSON webhook, convert every key to snake_case with ActiveSupport's two-regex `underscore` (`inflection.underscore` in Python) | 4236273986 | Python |

TreeRouter's checksum equals Router's (3339975284) on purpose: static segments win over parameters,
with backtracking, so it picks the same route as Router's first-match order for every path. It
measures the same job done the way Rails and Roda do it. Router stays, because Django and Starlette
loop over one regex per route. Report both and say which frameworks each represents.

**What the JIT statistics show (counters only, no timing).** Every draft has `side_exit_count: 0`
under `--yjit-stats` after 12 runs. Under `--zjit-stats` the largest non-inlined C calls are:
- Policy: `Kernel#public_send`, 94% of non-inlined C calls. Pundit's dispatch idiom is a
  call ZJIT doesn't yet inline.
- ComponentRender: `ERB::Util.html_escape` and `Hash#each`.
- Serializer: `Integer#to_s` and `String#rjust`, from the money formatter.
- FormValidate: `String#strip`, `Array#include?`, `Regexp#match?`.
- CsvImport: `CSV::Parser::Scanner#scan_all` and `StringScanner#scan`, the csv gem's Ruby-level
  scanner.

### Fairness decisions in the drafts, and borderline points

- **The Python side uses its fastest idioms.** Value objects are `@dataclass(slots=True)` or classes
  with `__slots__`. Regexes are compiled once at module level. Strings are built with list `append`
  plus `join`. Python gets `dict.get` and `frozenset` membership where Ruby uses `Hash#[]` and
  `Array#include?`. Ruby uses plain classes with `attr_reader`, and `Struct` for records.
- **Policy lookup is a hash from record class to policy class in both.** Real Pundit derives the
  class name string and constantizes it per call, which is slower. Doing that in Ruby only would
  be unfair to Ruby, and doing it in both would add string work unrelated to authorization.
- **Ruby uses `public_send(:update?)`; Python uses `getattr(policy, "update")()`.** These are the
  dispatch idioms of Pundit and of Python's policy libraries.
- **ComponentRender calls `open_tag`/`close_tag` explicitly in both.** Phlex's idiom is blocks
  (`div(class: "card") { ... }`). Python has no cheap equivalent (`with` plus a generator-based
  context manager costs more), so a block version would test the language feature, not the
  rendering. It could be reported as a separate, labelled "idiomatic Phlex" variant if wanted.
- **FormValidate parses integers with `Integer(s, exception: false)` in Ruby and `try: int(s)` in
  Python.** Both are idiomatic. Bad input is 5% of rows, so Python's exception path stays rare.
- **CsvImport is a borderline standard-library case on the Ruby side.** Since Ruby 3.4, `csv` is a
  bundled gem, not a default gem. It installs with Ruby and `require "csv"` works without Bundler,
  but a Rails app must list it in its Gemfile. I kept it as standard library. It is the workload
  most likely to favour Python, so including it works against the result the user wants.
- **WebhookIngest uses the regexes from ActiveSupport `underscore` and Python `inflection`.** A
  hand-written character loop would favour Ruby, but neither ecosystem writes it that way.
- **Inner counts are not calibrated.** Choosing `WEB` inner sizes (a few hundred ms per iteration)
  is left to the measurement agent, since timing is not allowed in this phase.

### Real-app shapes that favour Python

A fair write-up should say these out loud:
- Anything regex-heavy: routing that loops over regexes (Django, Starlette), Markdown and text
  cleanup, log parsing, inflections (underscore, camelize, pluralize), and email and URL validation
  in bulk.
- Crypto per request: signed cookies, JWT HS256, webhook signature checks, password hashing (bcrypt
  is C in both, so a tie).
- CSV and spreadsheet imports. Date and time parsing from strings.
- Reporting that leans on `sorted`, `sum` and `Counter` over large lists. In production this usually
  moves into SQL, which helps neither language.
- Numeric and data work in general. NumPy and pandas are outside the standard-library rule, but in
  a real app they decide the matter for Python.

## Strategy: fair ways to make Ruby win more of the suite

Ranked by how much they should move the result. Each stays inside the rules (same algorithm, same
output, idiomatic code, standard library, equivalent build options).

1. **Complete the suite's coverage of a request with the nine drafts.** If the predictions hold, the
   web suite goes from 3 of 8 Ruby wins to about 10 of 17. Every added stage appears in every
   CRUD app, and two added shapes go to Python. Write it up as coverage, and publish the per-workload
   table, not only a total.
2. **Report both router designs** (above). Router and TreeRouter compute identical results.
3. **A PGO+LTO Ruby build.** Python is built `--enable-optimizations --with-lto`. Ruby has no such
   configure switch, but clang PGO (`-fprofile-generate`, train on the web suite plus railsbench,
   `-fprofile-use`) and `-flto` are the equivalent, and fair. Train on a mix, not on the benchmark
   alone, and say so. (Another lane owns the build; I make no prediction about the gain.)
4. **Per-workload JIT choice stays as "best config each".** Python also gets its better of JIT off
   and on. Also report one fixed Ruby config (ZJIT for everything), so readers see the cost of not
   choosing per workload.
5. **Profile the two C-path losses for fixes a Rails app also gets.** These are upstream patches,
   not benchmark edits:
   - SessionSign: reuse an `OpenSSL::HMAC` or digest object, or have ruby/openssl cache the fetched
     `EVP_MAC`. The README already shows a `Digest`-based HMAC doubling Ruby's single-core rate.
     Rails `MessageVerifier` would get the same gain.
   - Router and TextProcessing: avoid allocating `MatchData` when the caller only needs captures, and
     add an Onigmo fast path for literal-prefix patterns.

   Any of these counts only once it ships in a Ruby release or a default gem. A local monkeypatch
   in the workload would not be fair.
6. **Don't use** GC tuning on the Ruby side only, `--yjit-call-threshold` games, or Ruby-only
   rewrites to non-idiomatic code. Don't swap Python to a slower idiom (plain classes instead of
   slots, `re.match` without precompiling). The README already shows GC tuning changes nothing for
   TextProcessing.
7. **Alternative implementations get their own rows.** TruffleRuby against PyPy and GraalPy.
   Spinel against Codon or mypyc. A Spinel row next to CPython with no AOT-Python row would be
   the one clearly unfair comparison available, so avoid it.

## External benchmarks that could show Ruby 4.1 (for the submission lane)

- kostya/benchmarks: versions sit in its Docker image. It runs Ruby 4.0.10 today, so a PR moving
  to 4.1.0 after December 25 is a one-line change.
- Benchmarks Game: the site maintainer picks the language versions and remeasures. Its Ruby is still
  3.4.0dev from December 2024, and a remeasure on 4.1 is the most visible single update.
- plb2: its Ruby is 3.3.0, so a PR with new timings needs the author to rerun.
- hanabi1224: versions are in its CI config. Its data is from August 2025.
- TechEmpower: Round 23's Rails and Roda Dockerfiles are `ruby:3.4`; Rails 8.1 and Ruby 4.1 updates
  go to `frameworks/Ruby/*` in TechEmpower/FrameworkBenchmarks and appear in the continuous runs.

## Files

- `research/new-workloads/ruby/new_workloads.rb`, `research/new-workloads/python/new_workloads.py`:
  the nine drafts.
- `research/new-workloads/ruby/harness.rb`, `research/new-workloads/python/harness.py`: harnesses,
  same CLI as `web/*/harness.*`.
- `research/new-workloads/check.sh`: checksum agreement across six configs, no timing.

To integrate, either add a `web2` suite in `bench/run.py` whose command points at
`research/new-workloads/<lang>/harness.<ext>`, or append the classes to `web/*/workloads.*`. The
Ruby classes nest their helper classes, and the three new module constants (`PLANS`,
`CATEGORIES`, `STATES`) and `Workloads.money` don't collide with anything in `workloads.rb`. The
Python helper classes (`SerCustomer`, `Query`, `Post`, `Node` and so on) don't collide with
anything in `workloads.py` either, whose only model class is `User`.
