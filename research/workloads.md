# Faster idiomatic Ruby for the workloads Python leads

Lane: the Ruby code of web Router, TextProcessing, ReportAggregate, SessionSign and RequestParse,
Benchmarks Game k-nucleotide and reverse-complement, and AWFY Mandelbrot (the one AWFY benchmark
Ruby loses in `results/awfy.json`). Written December 22, 2026, on Ruby master 3732ab9a9f and
CPython main from `opt/`.

**No timing claims here.** Other agents loaded the machine the whole time (load average 15 to 53).
The figures below are of three kinds: checksums and output hashes (exact), objects allocated per
run from `GC.stat` (exact), and "steering" ratios from short interleaved best-of runs, which only
told me which variant to keep. The measurement agent should time every candidate on a quiet
machine. The steering scripts are in `research/workloads/` (see its `README.txt`).

## What to run

Every web variant is a file in `web/ruby/variants/` that replaces one class in `Workloads`. It
requires `../workloads` itself, so it loads with `-r` in front of the normal harness, and
`bench/run.py` needs only a new config:

```
"ruby-4.1dev-zjit-fair": {"lang": "ruby", "cmd": [RUBY, "--zjit", "-r", ROOT + "/web/ruby/variants/all_fair.rb"]},
```

`all_fair.rb` loads one variant per workload, the four that need no Python counterpart. A single
variant loads the same way (`-r .../variants/router_find.rb`). `variants/check.rb` checks every
variant's checksum against Python's and prints allocations per run:

```
opt/ruby-master/bin/ruby web/ruby/variants/check.rb
```

All variants pass on master under the interpreter, YJIT and ZJIT, and on Homebrew Ruby 4.0.5.

Python counterparts, for the variants whose trick Python could also use, are in
`research/python_counterparts/`. Each patches one class into `workloads.py` and runs the normal
`harness.py`, so `bench/run.py` can run it as a config whose script is that file:
`opt/python-main/bin/python3 research/python_counterparts/session_sign_hmac_copy.py SessionSign 12 60`.
They pass on CPython main and 3.14.5.

Benchmarks Game variants are in `benchmarksgame/variants/`; run them with the same command line as
the programs they replace (`ruby --yjit -W0 FILE 0 < input`).

## Summary

| Workload | Variant | Fair as is? | Output | Allocs/run (base) | Steering vs Ruby base | Steering vs Python |
|---|---|---|---|---|---|---|
| Router | `router_find.rb` | yes | match | 4,014 (6,878) | about 0.5x | Ruby ahead |
| Router | `router_match_p.rb` | yes | match | 4,014 (6,878) | about 0.6x | Ruby ahead |
| RequestParse | `request_parse_cgi.rb` | yes, with a note | match | 42,911 (44,635) | about 0.77x | Ruby ahead |
| SessionSign | `session_sign_hmac_template.rb` | only next to `session_sign_hmac_copy.py` | match | 10,000 (10,000) | about 0.55x | Ruby ahead of both Python versions |
| ReportAggregate | `report_aggregate_loops.rb` | yes | match | 439 (438) | 0.7x to 0.87x | Python still ahead |
| ReportAggregate | `report_aggregate_topn.rb` | only next to `report_aggregate_nsmallest.py` | match | 436 (438) | about 0.7x | about even |
| ReportAggregate | `report_aggregate_data.rb` | only next to `report_aggregate_dataclass.py` | match | 439 (438) | about 0.75x | Python's dataclass version well ahead |
| TextProcessing | `text_processing_strip.rb` | yes | match | 51,735 (51,617) | no visible change | Python well ahead |
| TextProcessing | `text_processing_tr_s.rb` | borderline (no Python counterpart exists) | match | 51,274 (51,617) | about 0.97x | Python well ahead |
| k-nucleotide | `knucleotide-ruby-py3port.rb` | yes: the Python program's algorithm | md5 match at 25M | | far below Ruby #1 | about even; ahead with `--yjit-call-threshold=1` |
| reverse-complement | `revcomp-ruby-bytesplice.rb` | yes | md5 match at 100M | | not settled | probably still behind |
| AWFY Mandelbrot | runtime flag, no code change | yes | verifies | | about 0.5x | Ruby ahead |

So with fair code changes Ruby moves ahead in Router, RequestParse and SessionSign (SessionSign
only when Python gets the same trick, and Ruby stays ahead then), about even in k-nucleotide and
ReportAggregate (top-N form), and still behind in TextProcessing and reverse-complement. The
remaining gaps are in C (Onigmo-driven `gsub`, string allocation, `Array#<=>`), which code in the
workload cannot reach; see "What only an interpreter change fixes".

## The pattern that pays most: let the JIT see the loop

Ruby master defines `Array#each`, `#map`, `#select` and `#find` in Ruby when a JIT is on
(`array.rb`, the `with_jit` block, with `Primitive.attr! :inline_block`), so YJIT and ZJIT compile
the loop together with its block. `each_with_index`, `index`, `count`, `sum`, `group_by`,
`sort_by`, `transform_values` and `to_h` with a block stay C functions that call the block once
per element through `rb_yield`. The JIT lane documents the cost of those calls (`research/jit.md`,
item 3, with a prototype that moves more iterators to Ruby). On the workload side, choosing `each`,
`map`, `select` and `find` where they read naturally gets the same effect today. Router went from
`each_with_index` to `find`, ReportAggregate from `group_by` and `count` to `each`.

The second pattern: a Ruby JIT compiles a method only after it has been called a number of times
(30 by default for both JITs, per `ruby --help`), and neither compiles a loop that is already
running. A hot loop inside a method called once or a few times stays in the interpreter. CPython's
JIT starts from hot backward jumps, so it does not have this blind spot
([PEP 744](https://peps.python.org/pep-0744/)). This decides AWFY Mandelbrot and part of
k-nucleotide (below).

## Router

**Variant `router_find.rb`: test routes with `Regexp#match?`, find the first hit with `Array#find`,
match only that route again for its params.** Each route is a `Data` value holding its position
and regexp (`Route = Data.define(:index, :regexp)`). The routes, their order and the first-match
rule are those of `workloads.rb`; the hit is matched twice, misses once, so Ruby does slightly
more regex work than before.

Why it helps: on a miss, `Regexp#match` still clears `$~`, which means finding the caller's
special-variable slot (`rb_vm_svar_lep` in the profile); `match?` touches no `$~`. Over the 44
routes and 1,000 paths (about 22,000 attempts a run, nearly all misses) a microbench of all
attempts put `match?` well below `match` and `=~` (`research/workloads/micro_re.rb`). Ruby's
regex engine is not the slow part: the same attempts with `match` ran a little faster than
Python's `fullmatch` loop (`micro_re.py`). `Array#find` then lets the JIT compile the scan.

Why a Ruby developer writes it: RuboCop's Performance/RegexpMatch rule asks for `match?` whenever
the MatchData is not used, and `find` is the plain way to say "first route that matches".
`router_match_p.rb` is the same idea with `Array#index { }`, for comparison.

Not kept: building params as Rails' Journey router does (names read once per route, values by
group number). `MatchData#named_captures` makes a new key string per capture on every call
(`match_named_captures_iter` in `re.c`), where Python's `groupdict` reuses the pattern's names,
but avoiding it made no visible difference here.

## RequestParse

**Variant `request_parse_cgi.rb`: decode the query and the form body with
`split("&")`, `partition("=")` and `CGI.unescape`, which is what Python's `parse_qsl` does.** I
checked that it returns exactly the pairs `URI.decode_www_form` returns, encodings included, for
all 600 strings.

Why it helps: `URI.decode_www_form` (uri 1.x, `uri/common.rb`) does more per call than
`parse_qsl`: an `ascii_only?` scan of the whole string, a binary copy, a `gsub!` on every key and
value even when nothing is escaped, and `force_encoding` plus `scrub!` on every key and value.
Python's `unquote` returns the string untouched when it has no `%`. `CGI.unescape` is C, from
`cgi/escape`, which Ruby kept as a default library when it moved the rest of `cgi` out in 3.5/4.0
([Feature #21258](https://bugs.ruby-lang.org/issues/21258)); it loads on master and 4.0.5.

The note: this replaces a library call with a three-line loop. Python's side is also a library
function, but one written in Python that does exactly this loop, so I count it fair. Report it as
a variant, not as the main number, if that reading is in doubt.

## SessionSign

**Variant `session_sign_hmac_template.rb`: key one `OpenSSL::HMAC` at setup and sign with
`@hmac.dup.update(data).hexdigest`.** Same HMAC-SHA256 output.

Why it helps: the gap is the openssl gem's per-call setup, not hashing. `OpenSSL::HMAC.hexdigest`
looks the digest up by name (`EVP_get_digestbyname`, so OpenSSL 3 fetches the implementation again
on each init), builds an `EVP_PKEY` from the key (`EVP_PKEY_new_raw_private_key`) and runs
`EVP_DigestSignInit` (`ext/openssl/ossl_hmac.c`). In a native profile of the workload, libcrypto
took 43% of the main thread, and SHA-256 itself (`sha256_block_armv8`) about 2.4%; the rest was
provider lookups, name maps and malloc. CPython's `_hashlib` caches the fetched `EVP_MD` and uses
`HMAC_CTX` (`Modules/_hashopenssl.c`, `hmac_new`). A copy of a keyed context skips all of it. In a
microbench, a Ruby template copy was cheaper than both `hmac.new` per call and Python's own
template `.copy()` (`research/workloads/micro_hmac.*`).

Fairness: `workloads.py` creates a new HMAC per signature, so this variant must be reported with
its counterpart `research/python_counterparts/session_sign_hmac_copy.py`, which keys once and
copies. In steering runs Ruby's template version was ahead of both Python versions. Rails'
`MessageVerifier` calls `OpenSSL::HMAC.hexdigest` per message, so the plain form is the more
common Ruby; the fix that helps everyone belongs in the openssl gem (below).

## ReportAggregate

**Variant `report_aggregate_loops.rb`: fill the month groups with one `each` into a Hash of arrays
and count refunds with `each`, as `workloads.py` does with its `defaultdict(list)` loop and
generator.** The two `sum` passes per month stay `Array#sum`, as Python keeps two `sum()` passes.
(One pass for both sums looked faster, but it is fewer passes than Python makes, so I left it out.)

Stage timings side by side (`research/workloads/ra_stages.*`) showed every hash-walking stage
roughly even with Python, and one outlier: `by_customer.sort_by { |id, total| [-total, id] }` over
200 entries cost about six times Python's `sorted(..., key=lambda kv: (-kv[1], kv[0]))`. Sorting
200 ready-made two-integer arrays alone cost about as much (`sortk.rb`). The cause is `rb_ary_cmp`:
every `Array#<=>` enters `rb_exec_recursive_paired` and calls `Integer#<=>` through
`rb_funcallv` per element. The JIT lane found the same thing independently and has a prototype
patch, `research/jit/patches/array-cmp-flat-fastpath.patch`.

Two flagged variants go further:

- `report_aggregate_topn.rb` takes the top 20 with `by_customer.min_by(20) { [-total, id] }`, a
  partial selection that returns the same 20 in the same order (keys are unique). It does fewer
  comparisons, so it is a different algorithm from a full sort; its counterpart is
  `report_aggregate_nsmallest.py` (`heapq.nsmallest` with the same key). In steering the two were
  about even.
- `report_aggregate_data.rb` stores orders as `Data.define(...)` values instead of symbol-keyed
  Hashes, as rows usually reach Ruby code as objects with readers. Its counterpart is
  `report_aggregate_dataclass.py` (`@dataclass(slots=True, frozen=True)`). Python gains more from
  this change than Ruby does, so this pair is Python's best ReportAggregate, not Ruby's.

Ruby can win ReportAggregate when `Array#<=>` gets the fast path; no fair code change gets it there
on master.

## TextProcessing

**Variant `text_processing_strip.rb`: trim the slug's end dashes with `delete_prefix("-")` and
`delete_suffix("-")` instead of `gsub(/\A-+|-+\z/, "")`.** The first `gsub` has already collapsed
runs to one dash, so the result is identical. Python trims with `str.strip("-")`, no regex; the
original Ruby was doing regex work Python skips. Effect: too small to see.

**Variant `text_processing_tr_s.rb` (borderline): replace separator runs with
`tr_s("^a-z0-9", "-")`.** `tr_s` is Ruby's translate-and-squeeze and produces the same slug as
`gsub(/[^a-z0-9]+/, "-")` for any input (checked on all titles plus edge cases with non-ASCII).
Python has no such primitive, so report it separately. Effect: small.

Why nothing bigger is available in the workload code: stage by stage
(`research/workloads/tp_stages.*`), Ruby's `html_escape` is faster than Python's, and Ruby loses
on `gsub` (1.5 to 1.8x Python's `re.sub` per pattern), whitespace `split` (about 1.9x) and the tag
strip. Searching is not the slow part: `BOLD.match?` over all lines cost the same as Python's
`search` (`gs.*`). The difference is the per-match machinery around it: allocating the result and
the replacement string, re-parsing the `'\1'` template on every match, `coderange_scan` on new
strings, and a fresh copy when nothing matched (Python returns the same object, because its
strings are immutable). The block form, `gsub!` on a copy and a `match?` guard were no faster.
Changing the regexes (one alternation, or running them over the whole post instead of per line) is
a different algorithm, and the second would change output, since `` [^`]+ `` crosses newlines.

A side finding for the interpreter lane: `ERB::Util.html_escape`, `String#downcase` and string
interpolation return strings with an unknown code range, so the next regex call on them scans the
whole string again; `split`, `gsub`, `join` and `dup` keep a known 7-bit range.

## k-nucleotide

**Variant `benchmarksgame/variants/knucleotide-ruby-py3port.rb`: the algorithm of
`knucleotide-python3-3.py`, in Ruby.** The Ruby and Python programs on the site use different
algorithms. Ruby #1 forks seven tasks, each of which walks the whole sequence building a substring
key per position (`seq[i, length]`). Python #3 translates the sequence to bytes 0 to 3, splits it
into one partition per core, counts frame 1 by deleting a nucleotide and measuring the shortening,
frame 2 with substring counts plus a replace trick for GG/AA/TT/CC, and frames 3 to 18 in one pass
with a rolling 2-bit integer key, one hashtable per frame. The port does each step the same way:
fork per partition (Python: a fork `Pool`), `String#delete` for `bytes.translate(None, n)`,
`String#gsub(string, string)` for `bytes.replace`, `Hash.new(0)` for `defaultdict(int)`, and only
the printed counts sent back (Marshal over a pipe; Python's `lean_call`). Ruby has no
`bytes.count(sub)`, so `count_substr` counts by the length lost to `gsub(sub, "")`, one C pass.

Output: md5 `f02cc90543a73d26a3bbf306227194b6` on `fasta25000000.txt`, the same as every config in
`results/benchmarksgame.json`, and identical to Python on two smaller inputs.

Two observations for the measurer:

- The hot loop is in `count_frequencies`, which each worker calls once, so neither JIT compiles it
  by default: with `--yjit-stats`, `--yjit-call-threshold=1` ran about 61 million more
  instructions in YJIT code on one partition (223M against 162M), the loop's share. Run this
  program with `--yjit --yjit-call-threshold=1` (or `--zjit --zjit-call-threshold=1`) as a second
  config; it is a runtime option, and Python's JIT already compiles hot loops.
- In one steering pair on the full input, the port with threshold 1 used about 87 CPU-seconds
  and Python 105 (12.5 s and 13.9 s wall). That reading comes from a loaded machine; the measurer
  should confirm it.

Memory: each worker holds hashtables of about 12 million entries for frame 18, as Python's
does. I did not measure the workers' peak memory; the measurer should record it.

## reverse-complement

**Variant `benchmarksgame/variants/revcomp-ruby-bytesplice.rb`: revcomp-ruby-4's
delete/reverse/translate, with three changes toward what revcomp-python3-5 does.** Stdin and
stdout in binary mode; the 60-column wrap copies each line into a buffer pre-filled with newlines
with `String#bytesplice` (Ruby 3.3+) instead of allocating a substring per line; and each forked
worker writes its own sequence to stdout, in input order, instead of piping it back to the parent
to print (order kept by a pipe per worker that closes when it finishes; Python uses a `Condition`
and a shared counter). Output md5 on the 100M input matches `results/benchmarksgame.json`
(`1739edba67b4a99c7a0415e63516c7b4`).

Expect a modest change at best. On one 127 MB sequence (`rc_stages.rb`), the wrap costs about as
much as delete, reverse and translate together, and `bytesplice` was only a little cheaper than
`byteslice` plus `<<`; IO::Buffer copies, `scan(/.{1,60}/m)` and `gsub(/.{60}/m)` were all slower
(`rc_wrap.rb`). Binary mode changed nothing measurable, because the strings already had a known
7-bit range. The critical path is the largest sequence (half the input) in one worker. Python
spends less CPU (2.5 s against 6.4 s in `results/`) because `bytes.translate` deletes and
translates in one pass and its wrap loop is cheap.

Not done: splitting one sequence across several workers. It would shorten the critical path, but
Python's program parallelizes only across sequences, so it would be a different decomposition.

## AWFY Mandelbrot: the JIT never starts

Ruby's AWFY Mandelbrot runs the whole computation in one call of `mandelbrot(size)`, and the
harness calls it 12 times per process, fewer than the JITs' default call threshold of 30. So
`results/awfy.json` shows the interpreter, YJIT and ZJIT at the same time (170.5, 169.9 and
169.5 ms); every other AWFY benchmark calls its methods thousands of times. With
`--yjit-call-threshold=1`, YJIT compiles it on the first call; with `--zjit-call-threshold=1`, ZJIT
compiles from the fourth iteration (it profiles first). In steering runs both roughly halved the
iteration time and came out below Python's.

Fair options, in order of preference: (1) a config with `--yjit-call-threshold=1` /
`--zjit-call-threshold=1` for AWFY, a runtime option for a gap Python's JIT doesn't have; (2) more
iterations for every language, so the second half that `bench/run.py` scores is past the
threshold. The code cannot change: AWFY requires identical code across languages.

## Audit: where the two sides are not doing the same work

Against Ruby (Ruby's library or binding does more):

- RequestParse: `URI.decode_www_form` validates and scrubs where `parse_qsl` does not (above).
- SessionSign: the openssl gem rebuilds an `EVP_PKEY` and re-fetches the digest per HMAC; CPython
  caches the digest and uses `HMAC_CTX` (above).
- TextProcessing: the slug's end trim used a regex where Python uses `str.strip` (fixed by
  `text_processing_strip.rb`). Ruby's `gsub` must return a new String when nothing matches; Python
  returns the same object.
- Router: `named_captures` allocates key strings per call; `groupdict` reuses interned names.
  Small here.
- Benchmarks Game k-nucleotide: Ruby #1 and Python #3 use different algorithms (above). The site
  compares fastest program against fastest program, so the current numbers are honest about the
  programs but not about the languages.
- Benchmarks Game reverse-complement: Ruby #4 sends a gigabyte back through pipes to the parent,
  which prints it; Python's workers write directly.

Against Python (Python's side does more, or Ruby gets a C path Python lacks):

- OrmHydrate: none left after the UTC fix in the README; both use a C date parser.
- HtmlRender: `html.escape` escapes `'` as `&#x27;` (6 bytes) and `ERB::Util.html_escape` as
  `&#39;` (5). The data has no `'`, so the checksums agree, but output with apostrophes would differ
  in length.
- SessionSign: Ruby's `Base64.urlsafe_encode64` pads and translates with `pack("m0")` and `tr!` in
  C; Python's `base64` calls `binascii` in C. Even.
- `text_processing_tr_s.rb` uses a Ruby primitive Python has no equivalent for (flagged).

Benchmarks Game pidigits and regex-redux are outside this lane: Python calls GMP and PCRE2 through
ctypes. The JIT lane traced master's pidigits slowdown to its GMP link (`research/jit.md`, item 5).

## What only an interpreter or library change fixes

For the interpreter lane, in order of what they would move here:

1. **`Array#<=>` without the recursion guard for flat arrays of Integers or Strings.** About six
   times Python's tuple compare in `sort_by` keys; the deciding cost in ReportAggregate. Prototype:
   `research/jit/patches/array-cmp-flat-fastpath.patch`.
2. **`String#gsub` per-match overhead.** About twice `re.sub`'s with the same search cost: cache
   the parsed replacement template per call, avoid the per-match replacement string, carry the
   7-bit code range into results. TextProcessing is almost all this, plus whitespace `split`.
3. **openssl gem HMAC setup.** Cache the fetched `EVP_MD` and keep the key as an `EVP_MAC_CTX` (or
   `HMAC_CTX`) that `hexdigest` reuses, so `OpenSSL::HMAC.hexdigest` costs what Python's `hmac.new`
   does. That would give Rails' `MessageVerifier` the gain of `session_sign_hmac_template.rb`
   without code changes. Source: `ext/openssl/ossl_hmac.c` (`ossl_hmac_initialize`); the move to
   `EVP_PKEY` dates from the migration off the low-level HMAC API
   ([AlmaLinux's backport of that patch](https://git.almalinux.org/rpms/ruby/blame/branch/c9s/ruby-3.1.0-Migrate-from-the-low-level-HMAC-API-to-the-EVP-API.patch)).
4. **`URI.decode_www_form` fast path**: skip `gsub!` when a component has no `%` or `+`, and skip
   `scrub!` when the input was ASCII-only (it raises otherwise).
5. **`Regexp#match` on a miss** costs noticeably more than `match?` because it clears `$~`; a
   cheaper miss path would help every router written the obvious way.
6. **JIT warm-up for once-called hot loops** (loop-count-triggered compilation or OSR): AWFY
   Mandelbrot and the k-nucleotide port show it.
7. **`MatchData#named_captures`** could use interned keys (`rb_enc_interned_str`) instead of a
   new key string per capture.

## Files

- `web/ruby/variants/`: `router_find.rb`, `router_match_p.rb`, `request_parse_cgi.rb`,
  `session_sign_hmac_template.rb`, `report_aggregate_loops.rb`, `report_aggregate_topn.rb`,
  `report_aggregate_data.rb`, `text_processing_strip.rb`, `text_processing_tr_s.rb`, `all_fair.rb`,
  `check.rb`.
- `research/python_counterparts/`: `_run.py`, `session_sign_hmac_copy.py`,
  `report_aggregate_nsmallest.py`, `report_aggregate_dataclass.py`.
- `benchmarksgame/variants/`: `knucleotide-ruby-py3port.rb`, `revcomp-ruby-bytesplice.rb`.
- `research/workloads/`: steering and profiling scripts.
