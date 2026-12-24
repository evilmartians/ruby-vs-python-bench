# Review of the two idiomatic audits

Reviewed: `research/idiomatic/ruby/` and `research/idiomatic/python/` (diff, NOTES.md, workloads file), against `web/ruby/workloads.rb` and `web/python/workloads.py`. I wrote neither audit.

## How I checked

- Read both diffs, both NOTES.md and both original files in full.
- Checksums, one iteration each, `harness.rb NAME 1 1` with `opt/ruby-master-fresh/bin/ruby` and `harness.py NAME 1 1` with `opt/python-main/bin/python3`: all 16 match `EXPECTED` in `web/ruby/variants/check.rb`. No timing runs; no timing results read.
- Ran RuboCop 1.92.3 (the audit used 1.91.0) with `TargetRubyVersion: 3.4` and `NewCops: enable` on the original Ruby file, the audited one, and a scratch file holding the alternative forms discussed below. ruff is not installed, so ruff rule citations are checked by name only.
- Read the cited Rails, Rack, WEBrick, ActiveModel and OpenSSL sources in `opt/gems-8b26712bad/gems/` and `opt/ruby-master-fresh/lib/`, the cited CPython sources in `opt/python-main/lib/python3.16/`, and downloaded current `main` of Django, Flask, Sinatra, the PEPs, the Google Python Style Guide and rubystyle.guide to check the rest.
- Checksummed every revision this review proposes (Ruby Router, both `--` fixes, Python request-line split).

## Verdict table

| Workload | Ruby change | Verdict | Python change | Verdict |
|---|---|---|---|---|
| JsonApi | nested `sum` in `run` | keep | (none; loops kept) | keep |
| JsonApi | drop redundant parens (setup) | keep | | |
| HtmlRender | `price` via `format("%d.%02d")` | keep | drop `h = html.escape` alias | keep |
| HtmlRender | one-line `if` becomes `case`/`when ...5` | keep, fix the citation | nested conditional becomes `if`/`elif`/`else` | keep |
| HtmlRender | | | long f-string split in two | keep |
| Router | `index { match? }` then `match` again | **revise** to a `match` method with early return | `match` method with early return and walrus | keep |
| Router | `flat_map` for patterns (setup) | keep | `re.sub` template instead of lambda (setup) | keep |
| Router | `gsub` with `'\1'`, regexp literal (setup) | keep | `v` renamed `value` | keep |
| RequestParse | `split(" ")` becomes `split` | keep | (none) | **revise**: `split(" ")` becomes `split()` (missed) |
| OrmHydrate | (none) | keep | `%` becomes f-string (setup) | keep |
| ReportAggregate | (none) | keep | `os_` renamed `orders` | keep |
| TextProcessing | (none) | keep | `rfind` plus `-1` check becomes `rsplit(" ", 1)[0]` | keep |
| SessionSign | extract `secure_compare` | keep | `%` becomes f-string (setup) | keep |
| SessionSign | split at first `--` (both, pre-existing) | **revise** to `rpartition("--")` | split at first `--` (both, pre-existing) | **revise** to `rsplit("--", 1)` |

## 1. JsonApi

**Ruby, nested `sum`: keep.** `sum` with a block is how Ruby writes a total, and rubystyle.guide/#functional-code ("Code in a functional way, avoiding mutation when that makes sense") covers it. Same additions in the same order. One correction to NOTES: `Performance/Sum` targets `inject(:+)` and `reduce`, so it says nothing about an `each` with `+=`, and no RuboCop cop flags the original loop (checked). The change rests on the style guide alone, which is enough.

**Ruby, `#{(100000 + i)}` to `#{100000 + i}`: keep.** `Style/RedundantParentheses` fires on the original. Setup only.

**Python, loops kept: keep.** Two plain loops with `total +=` are what most Python developers write for a nested total. The cited rule is real (Google Python Style Guide 2.7.4: "multiple for clauses or filter expressions are not permitted"), but it only rules out the two-clause generator. The direct counterpart of Ruby's form, `sum(sum(... for item in order["items"]) for order in orders)`, has one clause per generator and is allowed by that guide. I would still keep the loops: nested `sum` over generators is uncommon in Python code and harder to read than in Ruby, where `sum` with a block is the everyday form. Suggest NOTES name the nested-`sum` alternative and reject it on readability, since the cited rule does not cover it.

**Symmetry.** Ruby uses its reduction idiom, Python its loop idiom. Each is right for its language, and neither choice has an obvious speed motive. A Python reader could ask why Ruby gets a one-expression total; the answer is that `sum` with a block has no Python equivalent of equal standing. Acceptable.

## 2. HtmlRender

**Ruby, `price` via `format("%d.%02d", cents / 100, cents % 100)`: keep.** Fixed-width numeric output is what `format` is for, and it mirrors Python's `:02d` format spec. Integer math, same string. `rjust` was also idiomatic, so this is a lateral move; harmless.

**Ruby, `case p[:stock] when 0 ... when ...5 ... else ... end`: keep, but correct the citations.** RuboCop flags the original with `Style/OneLineConditional`, whose message is "Favor multi-line if over single-line if/then/else/end constructs", so the cop asks for a multi-line `if`. `Style/CaseLikeIf` does not fire on the original, and does not fire on a multi-line `if`/`elsif` with the same tests either (checked), because `stock < 5` is not an equality test. rubystyle.guide/#case-vs-if-else ("Prefer case over if-elsif when compared value is the same in each clause") is the honest basis, and its examples are equality tests. A multi-line `if`/`elsif`/`else` would be equally idiomatic and would mirror Python exactly; `case` with a beginless range is modern Ruby (2.7+) and reads well. Either is fine. Same branches for every integer.

**Python, `h = html.escape` removed: keep.** A one-letter local alias of a library function is either a port of the Rails `h` helper or the CPython local-lookup speed trick; production Python calls `html.escape` (or `from html import escape`). Removing it makes Python do slightly more lookups, so the change has no speed motive in Python's favor.

**Python, nested conditional expression becomes `if`/`elif`/`else`: keep.** Google guide 2.11.4: "Use a complete if statement when things get more complicated." Verified. The PEP 308 claim in NOTES is an inference: PEP 308 motivates the expression as a fix for the `and`/`or` idiom and says nothing either way about chaining.

**Python, long f-string split into two adjacent literals: keep.** Same string.

**Symmetry.** Both sides moved a one-line three-way choice to their multi-line form. Ruby keeps its `h` method while Python lost its `h` alias; that is fair, because `h` is a named helper in Ruby (Rails defines it, and `ERB::Util` itself defines `h` as an alias of `html_escape`), while Python's alias was a local binding. Optional for Ruby: `include ERB::Util` and use the stdlib's own `h` instead of redefining it. Not required.

Python NOTES says "Ruby's version is an if/elsif/else expression"; it is now a `case`. Update the sentence.

## 3. Router

**Ruby `run`: revise.** The audited code finds the route with `@routes.index { |_, re| re.match?(path) }` and then runs the winning regexp again with `match` to read its params. Python runs each tried regexp once. For every hit, Ruby now does an extra regexp match that Python does not, so the two sides no longer do the same work. The idiom does not require it. Python's audit moved the search into a method that returns from inside the loop; the same shape is ordinary Ruby, passes RuboCop with no offenses (checked), and matches once:

```ruby
def match(path)
  @routes.each_with_index do |(_pattern, regexp), index|
    if (md = regexp.match(path))
      return [index, md.named_captures]
    end
  end
  [-1, {}]
end

def run
  acc = 0
  @paths.each do |path|
    index, params = match(path)
    acc = Workloads.mix(acc, index + 1)
    params.each_value { |v| acc = Workloads.mix(acc, v.length) }
  end
  acc
end
```

Checksum with this revision: 3339975284, as expected. Returning from a block inside a method is common Ruby, and the parenthesized assignment in the condition is the form `Lint/AssignmentInCondition` allows.

The Rails precedent in Ruby NOTES is weaker than stated. In `actionpack-8.1.4.1/lib/action_dispatch/journey/router.rb` the line numbers are right (`r.path.match?(path_info)` at 51, `r.path.match(path_info)` at 67), but line 51 only pre-filters `custom_routes`, the routes Journey's simulator cannot handle. Most candidates come from `filter_routes`, the simulator, with no `match?` call. So "Rails matches the winner twice too" holds for custom routes only. `r.path` is also a `Journey::Path::Pattern`, a wrapper over a regexp.

If the Ruby side keeps `index` plus a second `match`, the extra work must be stated next to the results. With the revision there is nothing to disclose, and the Ruby and Python `run` methods have the same shape.

**Ruby setup: keep all three.** `flat_map` for the route list, `gsub(/:(\w+)/, '(?<\1>[^/]+)')` instead of a block with `$1` (`Style/PerlBackrefs` fires on the original), and `/\A#{source}\z/` instead of `Regexp.new("\\A#{source}\\z")`. Citation corrections: `Style/MapIntoArray` does not fire on the original (the chained `patterns << a << b` form is outside what it detects), and `Style/RegexpLiteral` is about `%r{}` versus slashes and does not fire on `Regexp.new`. The changes stand on the style guide (functional code; regexp literals) without those cops.

**Python `match` method with early return: keep.** Idiomatic, the walrus is the PEP 572 motivating example (verified: `if (match := pattern.search(data)) is not None:`), and it does one match per tried route. The Django precedent is accurate: `URLResolver.resolve` (`django/urls/resolvers.py`, line 671 on `main`) loops over `url_patterns`, returns the first `ResolverMatch`, and raises `Resolver404` after the loop (it signals a miss per pattern with an exception, a detail that does not affect the point).

**Python setup, `re.sub` template instead of lambda: keep.** Mirrors Ruby's `gsub` change. The second `re.sub` correctly keeps its lambda because it calls `rng`.

**Python `v` to `value`: keep.** Cosmetic.

Python NOTES calls its change "the counterpart of the Ruby side's move to `find`"; Ruby used `index`. Update the sentence.

## 4. RequestParse

**Ruby `lines[0].split(" ")` to `lines[0].split`: keep.** `Style/RedundantArgument` fires on the original. In Ruby both spellings are the awk-style whitespace split.

**Python: missed spot, revise `lines[0].split(" ")` to `lines[0].split()`.** CPython's own request-line parser writes `words = requestline.split()` (`http/server.py`, line 312). This also fixes a small asymmetry the original carried: Ruby's `split(" ")` splits on runs of whitespace, Python's `split(" ")` splits on each single space. After both changes the two sides split the same way. Same output on this data (checked on all 300 requests).

**Unchanged on both sides: keep.** `URI.decode_www_form` and `parse_qsl(..., keep_blank_values=True)` are the stdlib calls; the header loop and the cookie split are the same shape on both sides. Ruby NOTES cites `WEBrick::HTTPUtils.parse_header` (line 171 is right) as the precedent for its header loop; that method fills a `Hash.new([].freeze)` from `each_line` with a regexp `case`, so it shares the "fill a hash in a loop" shape, not the exact code. Python's Django cookie citation is accurate: `parse_cookie` in `django/http/cookie.py` hand-splits on `;` and `=`. Its claim about why Django moved off `SimpleCookie` is history I did not check.

## 5. OrmHydrate

**Ruby unchanged: keep.** `Integer()` over `to_i` matches Python's `int()` contract (the ActiveModel citation is right: `cast_value` does `str.to_i rescue nil`). `Time.new(row[6], in: "UTC")` is the strict parser, the right counterpart to `datetime.fromisoformat`; `Time.parse` is more common in the wild but heuristic. Ruby builds a UTC time where Python builds a naive one, a small pre-existing difference both NOTES acknowledge; it does not change the checksum and I would leave it.

**Python `%` to f-string in setup: keep.** ruff UP031 is the printf-formatting rule. Untimed, rows identical. Django's `update_error_dict` uses `setdefault(field, []).extend(...)`, close enough to support `setdefault(...).append`. Django's `parse_datetime` does try `datetime.datetime.fromisoformat` first (`django/utils/dateparse.py`, line 114).

## 6. ReportAggregate

**Ruby unchanged: keep.** The most idiomatic of the eight. Rejecting `min_by(20)` (partial selection where Python sorts in full) is the even-handed call.

**Python `os_` to `orders`: keep.** Same reasoning on `heapq.nsmallest` as Ruby on `min_by`: both sides sort in full, which keeps the algorithm the same. Counter rejected for tie order, correctly.

## 7. TextProcessing

**Ruby unchanged: keep.** Inline regexp literals are compiled once by Ruby, so leaving them inline is idiomatic and costs nothing. Keeping `gsub(/\A-+|-+\z/, "")` for the slug trim is right: Ruby's `strip` only trims whitespace, and the regexp trims runs like Python's `strip("-")`. Rails citations verified: 8.0.3 trims with `gsub!(/^-|-$/i, "")`, and 8.1.4.1 uses `squeeze!` (line 143) and `delete_prefix!`/`delete_suffix!` (lines 149 and 150).

**Python `rsplit(" ", 1)[0]`: keep.** Same result in every case, including a cut with no space, a leading space and a trailing space; the audit checked every post at four widths. It allocates a small list where `rfind` did not, which is the cost of the idiom and changes no algorithm. The `importlib` citation is right (`_bootstrap_external.py`, line 741).

**Symmetry.** Python precompiles its regexps at class level and Ruby uses literals. Each is its language's norm, and both compile once.

## 8. SessionSign

**Ruby `secure_compare` extraction: keep.** Pure extraction with the same body as `ActiveSupport::SecurityUtils.secure_compare` (line 32) and `Rack::Utils.secure_compare` (line 448), both verified. Rejecting `OpenSSL.secure_compare` is right: it hashes both inputs with SHA-256 first (a different algorithm from `hmac.compare_digest`), and its own doc comment (`openssl.rb`, lines 26 to 35) recommends `fixed_length_secure_compare` when lengths are known. A hex HMAC-SHA256 is always 64 bytes.

**Python `%` to f-string in setup: keep.** Untimed, sessions identical.

### The `--` split: fix it on both sides

The bug is real. Splitting at the first `--` breaks as soon as the base64url payload contains `--` or ends in `-`. I built one: a session whose flash is the single character "Ͼ" (U+03FE) encodes to `eyJmbGFzaCI6Is--In0`. With the current code the signature check fails on that cookie; splitting at the last `--` verifies it. The hex digest never contains `-`, so the last `--` is always the separator.

Recommendation, one idiom per language:

- Ruby: `value, _, digest = cookie.rpartition("--")`. This is exactly what `rack-session` does for legacy HMAC cookies: `session_data, _, digest = cookie_data.rpartition('--')` (`rack-session-2.1.1/lib/rack/session/cookie.rb`, line 234). Rails 8.1 `MessageVerifier#separator_index_for` finds the separator by counting back the digest length from the end, which is the same rule. A regexp `split` would be more obscure.
- Python: `value, digest = cookie.rsplit("--", 1)`, as Django's `Signer.unsign` writes it (`value, sig = signed_value.rsplit(self.sep, 1)`, `django/core/signing.py`, line 250 on `main`).

On this data the checksum is unchanged: 53 of the 500 payloads contain a `-`, none contains `--`, none ends in `-`. Both revised versions return 3114018251.

## Reference check

| Cited | Result |
|---|---|
| Journey `router.rb` lines 51 and 67 (Ruby) | Line numbers right. Line 51 applies to `custom_routes` only, so the "Rails matches twice" precedent is narrower than stated. |
| `security_utils.rb` 32, Rack `utils.rb` 448, `message_verifier.rb` 353 and 374 (Ruby) | Verified. |
| `openssl.rb` 26 to 35 (Ruby) | Verified. |
| ERB compiles to `+''` with `<<` (Ruby) | Verified with `ERB.new(...).src`. |
| WEBrick `httputils.rb` 171 (Ruby) | Line right; similar shape, different code. |
| ActiveModel `integer.rb` `cast_value` (Ruby) | Verified. |
| ActiveSupport `transliterate.rb` 8.0.3 and 8.1.4.1 lines 141 to 150 (Ruby) | Verified. |
| Sinatra `route!` destructures `pattern, conditions, block` (Ruby, from memory) | Verified on GitHub `main`: `routes&.each do \|pattern, conditions, block\|`, `lib/sinatra/base.rb` line 1064. |
| rubystyle.guide anchors `#functional-code`, `#sprintf`, `#ternary-operator`, `#case-vs-if-else`, `#no-perl-regexp-last-matchers`, `#predicate-methods` (Ruby) | All exist. `#case-vs-if-else` is about equality tests. |
| RuboCop cops (Ruby) | Fire on the original as cited: `RedundantParentheses`, `OneLineConditional`, `PerlBackrefs`, `Next`, `RedundantArgument`, `IfUnlessModifier`, `LineLength`. Do not fire: `CaseLikeIf`, `MapIntoArray`, `RegexpLiteral`. `Performance/Sum` is about `inject`/`reduce`. |
| Flask `DefaultJSONProvider.response` compact separators (Python, from memory) | Verified, `src/flask/json/provider.py` lines 208 to 211. |
| Django `URLResolver.resolve` (Python, from memory) | Verified, line 671. |
| Django `parse_cookie` (Python, from memory) | Code verified; the history of leaving `SimpleCookie` not checked. |
| Django `update_error_dict` (Python, from memory) | Verified; it uses `setdefault(...).extend`. |
| Django `parse_datetime` tries `fromisoformat` first (Python, from memory) | Verified, line 114. |
| Django `b64_encode`/`b64_decode` (Python, from memory) | Verified; `b64_encode` uses `.strip(b"=")`, NOTES says `rstrip`. Same effect on base64. |
| Django `Signer.unsign` uses `rsplit` (Python and brief) | Verified, line 250. |
| Django `slugify` ends with `.strip("-_")` (Python, from memory) | Verified. |
| CPython `wsgiref/simple_server.py` 80, `importlib/_bootstrap_external.py` 741, `http/server.py` 384 (Python) | Verified. |
| Google Python Style Guide 2.7 and 2.11 (Python) | Verified, quoted above. |
| PEP 572 example, PEP 8 `''.join()` (Python) | Verified. The PEP 8 recommendation is framed as a performance note for library code. |
| PEP 308 "not for multi-way branching" (Python) | PEP 308 says nothing on chaining; an inference. |
| ruff UP031, PERF401, A003 (Python) | Rule names and meanings correct; ruff not run. |

## Missed spots

Python:
1. `lines[0].split(" ")` in `RequestParse.run` should be `split()` (CPython `http/server.py` line 312). Recommended.
2. `Router.__init__` builds `self.routes` with `append` in a `for` loop where Ruby uses `map`; a list comprehension, `[(pat, re.compile(re.sub(...))) for pat in patterns]`, is the Python counterpart. Setup only, optional.
3. NOTES has two stale cross-references (Ruby's `find`, Ruby's `if`/`elsif`).

Ruby:
1. Router `run`, as above. Required for equal work, or disclose.
2. NOTES citations to correct: `Style/CaseLikeIf`, `Style/MapIntoArray`, `Style/RegexpLiteral`, `Performance/Sum`, and the Journey and WEBrick precedents.
3. Optional: `include ERB::Util` to use the stdlib's `h` rather than redefining it.

I found nothing else in the untouched code of either file that reads like a port. The shared helpers (`Rng`, `mix`, `sentence`, word lists) are idiomatic on both sides.

## Overall verdict

The two audits held themselves to the same standard: each changed only what read like a port, rejected the speed-shaped variants on its side (`min_by`, `heapq.nsmallest`, `hmac.digest`, keyed HMAC templates, `tr_s`, `OpenSSL.secure_compare`), kept data shapes and algorithms, and verified checksums. I found no change picked for speed in either direction.

Not yet publishable as is, for three reasons, all small:

1. Ruby Router matches the winning route twice. Revise to the early-return method above (same shape as Python, same work), or state the extra match next to the results.
2. Both sides split the cookie at the first `--`. Switch Ruby to `rpartition("--")` and Python to `rsplit("--", 1)` together; checksum unchanged.
3. Python's request line should use `split()`, which also makes the two sides' splitting identical.

Also correct the citations listed above, so neither NOTES file cites a rule that does not fire. With those changes, the pair is even-handed enough to publish: the remaining differences (nested `sum` versus loops, `case` versus `if`/`elif`, an `h` helper versus `html.escape`, literals versus compiled class constants) are each language's own idiom, and none gives either side less work than the other.

## Follow-up, December 24, 2026

Router went a third way: `find` over route objects in Ruby (`Data.define(:index, :regexp)`) and a
`Route` NamedTuple in Python, with the extra match on a hit stated next to the results. Rails
routes store their position (`Journey::Route#precedence`), which answers the stored-index
objection. The `--` fixes and Python's `split()` were applied as recommended. Details in
ruby/NOTES.md and python/NOTES.md, December 24 sections.
