# Idiomatic Ruby audit of the 8 web workloads

`workloads.rb` here is `web/ruby/workloads.rb` with the changes below; `workloads.diff` is the
unified diff against it; `harness.rb` is an unchanged copy of `web/ruby/harness.rb`, so
`ruby research/idiomatic/ruby/harness.rb Router 1 1` runs this file.

## How each change was judged

- The test for every line: what an experienced Rubyist writes first, in production code, for
  clarity. No timings were run or read. The earlier variants in `web/ruby/variants/` were read for
  ideas and judged on idiom only.
- Same steps, same data, same first-match rules, same order as `web/python/workloads.py`. Hashes
  stay hashes; no `Data` or `Struct` records were introduced.
- Corrections from `research/idiomatic/REVIEW.md` are folded in: four cop citations that do not
  fire on the original were removed or corrected, two precedents were narrowed, SessionSign now
  splits the cookie at the last `--`, and the Router choice is written up as open (section 3).
- As an outside check, RuboCop 1.91.0 with rubocop-performance 1.27.0 was run on both files with the
  default config and `NewCops: enable`. Ignored as house style: `Style/StringLiterals` (the file
  uses double quotes throughout, as Rails and standardrb do), `Style/NumericLiterals`, `Metrics/*`,
  `Style/Documentation`, `Naming/MethodParameterName`. The offenses that remain after the changes
  are listed at the end, with the reason each one stays.
- Shared helpers (`Rng`, `mix`, `sentence`, the word lists) are unchanged. They are idiomatic, and
  they produce the data both languages share.

## 1. JsonApi: one change in `run`, one in setup

**`run`: sum the items with `Enumerable#sum` instead of a counter mutated inside `each`.**

Before:

```ruby
total = 0
JSON.parse(body).each do |order|
  order["items"].each { |item| total += item["qty"] * item["price_cents"] }
end
```

After:

```ruby
total = JSON.parse(body).sum do |order|
  order["items"].sum { |item| item["qty"] * item["price_cents"] }
end
```

Reason: a total is a reduction, and `sum` with a block (Ruby 2.4+) is how Ruby writes one. A
local counter bumped from inside `each` is the shape a port from a `for` loop takes. Reference:
Ruby Style Guide, "Functional code" (rubystyle.guide/#functional-code: code in a functional way,
avoiding mutation when that makes sense). No RuboCop cop flags the original loop:
`Performance/Sum` covers `inject(:+)` and `reduce`, not `each` with `+=`, so the change rests on
the style guide alone. Same additions in the same order, same integer.

Alternative, not taken: `JSON.parse(body).flat_map { |o| o["items"] }.sum { |i| i["qty"] * i["price_cents"] }`.
Equally common; the nested `sum` keeps the order/item structure visible and builds no
intermediate array of items.

Kept: `JSON.generate(@orders)`. `@orders.to_json` is the Rails spelling, but in plain Ruby with
`require "json"` both are common and `JSON.generate` names the operation and mirrors `JSON.parse`.

**Setup: `"ORD-#{(100000 + i)}"` became `"ORD-#{100000 + i}"`.** Redundant parentheses
(`Style/RedundantParentheses`). Not timed.

## 2. HtmlRender: two changes

**`price`: zero-pad with `format` instead of `to_s.rjust`.**

Before: `"#{cents / 100}.#{(cents % 100).to_s.rjust(2, "0")}"`
After: `format("%d.%02d", cents / 100, cents % 100)`

Reason: fixed-width numeric output is what `format` is for, and it is the direct counterpart of
the Python side's `f"{cents // 100}.{cents % 100:02d}"`. `format` over `String#%` per
`Style/FormatString` (default `EnforcedStyle: format`, rubystyle.guide/#sprintf). Integer math
only, same string.

Alternatives, not taken: `format("%d.%02d", *cents.divmod(100))` (correct, but the splat is a
small puzzle for a reader); `format("%.2f", cents / 100.0)` (common, but it moves money through a
Float, a different algorithm). `Style/FormatStringToken` would prefer annotated tokens
(`%<dollars>d`); the file already uses unannotated tokens in setup (`format("%08x%08x", ...)`) and
it is a cop many projects turn off, so the new line follows the file.

**The CSS class: `case`/`when` instead of a one-line `if`/`elsif`/`else`.**

Before:

```ruby
css = if p[:stock] == 0 then "sold-out" elsif p[:stock] < 5 then "low" else "ok" end
```

After:

```ruby
css = case p[:stock]
      when 0 then "sold-out"
      when ...5 then "low"
      else "ok"
      end
```

Reason: a three-way choice on one value is a `case` in Ruby. The one-line `if ... then ... elsif`
reads like a transcription of Python's chained conditional expression. The basis for `case` is
rubystyle.guide/#case-vs-if-else ("Prefer case over if-elsif when compared value is the same in
each clause"); its examples are equality tests, and here one branch is `< 5`. RuboCop flags the
original only with `Style/OneLineConditional` (rubystyle.guide/#ternary-operator), whose message
asks for a multi-line `if`, not for a `case`. `Style/CaseLikeIf` does not fire on the original,
nor on a multi-line `if`/`elsif` with the same tests, because `stock < 5` is not an equality test.
`when ...5` is `(...5) === stock`, which is `stock < 5`, tested after `when 0`, so the branches
are the same as before for any integer. Layout follows RuboCop's defaults
(`Layout/CaseIndentation`, `Layout/EndAlignment`).

Alternative, equally idiomatic: a multi-line `if`/`elsif`/`else` with the same tests. It is what
`Style/OneLineConditional` literally asks for and it mirrors the Python side exactly. `case` with a
beginless range (Ruby 2.7+) was kept because it states that one value is being classified.

Kept, already idiomatic: the `+""` buffer with `<<` (this is exactly what ERB compiles a template
to: `ERB.new("<p><%= x %></p>").src` gives `_erbout = +''; _erbout.<< "<p>".freeze; ...`); the
`h` helper over `ERB::Util.html_escape` (the Rails helper name); `truncate` with `s[0, n - 3]`;
symbol keys for in-process hashes.

## 3. Router: `run` rewritten (two candidate forms; the published form is in the December 24 section), setup tidied

Before:

```ruby
index = -1
params = {}
@routes.each_with_index do |(_, re), i|
  if (m = re.match(path))
    index = i
    params = m.named_captures
    break
  end
end
acc = Workloads.mix(acc, index + 1)
```

The sentinel `-1`, the pre-set `{}`, and `break` out of `each_with_index` are a transcription of
Python's `for ... break`, and RuboCop's `Style/Next` flags the loop body. Two idiomatic rewrites
are on the table. Both return checksum 3339975284. Which one to publish is still open; this
section describes both and does not pick.

**Form A, in `workloads.rb`: `Array#index` with `match?`, then match the winner again.**

```ruby
index = @routes.index { |_pattern, regexp| regexp.match?(path) }
params = index ? @routes[index].last.match(path).named_captures : {}
acc = Workloads.mix(acc, index ? index + 1 : 0)
```

- For: `Array#index` with a block is Ruby's method for "position of the first element that
  matches", and `match?` is the predicate form. It reads as one line per idea.
- `index` rather than the `find` from the brief: the checksum mixes in the route's position, and
  `index` returns it directly. `find` returns the route, so it would need a position stored in
  each route (a field that exists only for the checksum) or a second scan (`@routes.index(route)`).
- Against: a path that hits runs the winning regexp twice, once with `match?` and once with
  `match`; Python runs it once with `fullmatch`. Misses run each route once, as before. If Form A
  is published, that extra match per hit has to be stated next to the results.
- Precedent, narrower than first written: `ActionDispatch::Journey::Router#recognize`
  (`opt/gems-8b26712bad/gems/actionpack-8.1.4.1/lib/action_dispatch/journey/router.rb`) calls
  `r.path.match?(path_info)` at line 51 and `r.path.match(path_info)` at line 67, but line 51
  pre-filters only `custom_routes`, the routes Journey's simulator cannot handle. Most candidates
  come from `filter_routes` with no `match?` call. So "Rails matches the winner twice" holds for
  custom routes only, and `r.path` is a `Journey::Path::Pattern` wrapping a regexp.

**Form B, in `router_single_match.rb` (the reviewer's alternative): a `match` method that returns
at the first hit.**

```ruby
def match(path)
  @routes.each_with_index do |(_pattern, regexp), index|
    if (m = regexp.match(path))
      return [index, m.named_captures]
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

- For: each tried route is matched once, the same work as Python, and the same shape as the
  Python audit's `match` method with early return. Returning from a block inside a method is
  common Ruby, and the parenthesized assignment in the condition is the form
  `Lint/AssignmentInCondition` allows. The reviewer reports no RuboCop offenses on it (RuboCop
  1.92.3).
- Against: it keeps the `-1` and `{}` sentinels (now as the method's miss value) and an explicit
  loop, and every miss runs `Regexp#match`, which builds no MatchData on a miss but is the
  capturing call rather than the predicate.
- Run it with `ruby -r ./research/idiomatic/ruby/router_single_match.rb research/idiomatic/ruby/harness.rb Router 1 1`;
  the file reopens `Workloads::Router` and replaces `run`.

Alternatives rejected for both forms:
- Each route as a `Data.define(:pattern, :regexp)` value. Reasonable for a router, and rule 3
  allows it, but Python stores `(pat, regex)` tuples, and Sinatra stores routes as arrays and
  destructures them in block params (`routes&.each do |pattern, conditions, block|`,
  `Sinatra::Base#route!`, `lib/sinatra/base.rb` line 1064 on `main`, checked by the reviewer).
  Arrays keep the same representation as Python.
- Match once inside an `index` block: `match = nil; @routes.index { |_, re| match = re.match(path) }`.
  It works, but assigning from inside a predicate block is a trick, and `match` where only
  truthiness is used is what `Performance/RedundantMatch` warns about.
- `router_find.rb` (Data route with a stored index plus `find`): rejected here for the stored index,
  then published on December 24 (last section).

**Setup (not timed):**
- `patterns = []` plus `RESOURCES.each { patterns << ... }` became `RESOURCES.flat_map { ... }`
  plus one `+=` for the nested routes. Basis: rubystyle.guide/#functional-code. `Style/MapIntoArray`
  does not fire on the original (the chained `patterns << a << b` form is outside what it
  detects). Same patterns, same order.
- `pat.gsub(/:(\w+)/) { "(?<#{$1}>[^/]+)" }` became `pat.gsub(/:(\w+)/, '(?<\1>[^/]+)')`: a
  replacement string with a backreference needs no block and no `$1` (`Style/PerlBackrefs`,
  rubystyle.guide/#no-perl-regexp-last-matchers).
- `Regexp.new("\A#{source}\z")` became `/\A#{source}\z/`: a regexp literal with interpolation is
  the Ruby spelling, and it drops the doubled backslashes. No cop backs this one:
  `Style/RegexpLiteral` is about `%r{}` versus slashes and does not fire on `Regexp.new`.

Kept: `patterns[rng.int(patterns.size + 3)] || "/missing/..."` (out-of-range `Array#[]` returns
`nil`, a common Ruby idiom); `named_captures` (the stdlib counterpart of `groupdict`).

## 4. RequestParse: one cosmetic change, otherwise unchanged

**`lines[0].split(" ")` became `lines[0].split`.** In Ruby, `split(" ")` is the awk-style
whitespace split, identical to `split` with no argument, so the argument only suggests a
single-space split that does not happen (`Style/RedundantArgument`). Same result.

Unchanged, already idiomatic:
- `URI.decode_www_form` is the stdlib call for `application/x-www-form-urlencoded`. The
  `request_parse_qsl.rb` and `request_parse_cgi.rb` variants hand-roll it and were rejected (rule 4).
- The header loop (`headers = {}` then `headers[k] = v` inside `each`) is a plain "fill a hash in
  a loop". `WEBrick::HTTPUtils.parse_header`
  (`opt/gems-8b26712bad/gems/webrick-1.9.2/lib/webrick/httputils.rb`, line 171) has a similar
  shape but different code: it fills a `Hash.new([].freeze)` from `each_line` with a regexp
  `case`. It supports the shape, not the exact code.
- `cookies` via `to_h { ... }`, multiple assignment with `_`-prefixed unused names, the ternary
  for `form`.

Alternatives, not taken: `headers = lines[1..].to_h { |line| ...; [k, v] }` (equally common, and
consistent with the cookie line; left alone because the current form is also standard);
`request_line, *header_lines = head.split("\r\n")` in place of `lines[0]` and `lines[1..]`
(idiomatic in both languages, so not a port artifact); `lines.drop(1)`, which
`Performance/ArraySemiInfiniteRangeSlice` suggests, is a speed cop and `lines[1..]` reads as well.

## 5. OrmHydrate: unchanged

Already idiomatic: `attr_reader`, a `valid?` predicate that fills an `errors` hash,
`(@errors[:x] ||= []) << msg` (Ruby's counterpart of `setdefault(...).append`), a regexp
constant with `match?`, `(13..120).cover?(@age)`, `to_h` for the serialized form.

Choices kept, with the alternatives:
- `Integer(row[0])` over `row[0].to_i`. `to_i` is what ActiveModel's integer type uses
  (`activemodel-8.1.4.1/lib/active_model/type/integer.rb`, `cast_value`), and it is more common in
  the wild, but it turns garbage into 0. `Integer()` raises on a bad value, the same contract as
  Python's `int()`. One caution for production code: `Integer("010")` reads octal, so
  `Integer(s, 10)` is the safe spelling (`Lint/NumberConversion`, off by default). The rows here
  have no leading zeros, so the result is the same.
- `Time.new(row[6], in: "UTC")` over `Time.parse`. `Time.new` with a string (Ruby 3.2+) is the
  strict stdlib parser, like Python's `datetime.fromisoformat`; `Time.parse` is heuristic and
  needs `require "time"`.
- `Hash.new { |h, k| h[k] = [] }` for `@errors` would also be common; `||= []` is at least as
  common and keeps a plain hash.

## 6. ReportAggregate: unchanged

Already idiomatic: `select`, a `Hash.new(0)` tally filled from `each`, `sort_by { [-total, id] }
.first(20)`, `group_by(...).transform_values`, `count` with a block, `sum` with a block. This is
the most Ruby-shaped of the eight.

Rejected variants:
- `report_aggregate_loops.rb` replaces `group_by` and `count` with `each` loops so a JIT can see
  the block. That is a workaround, not an idiom.
- `report_aggregate_topn.rb` uses `min_by(20)`, a partial selection where Python sorts in full.
  Idiomatic Ruby, but a different algorithm (rule 2).
- `report_aggregate_data.rb` introduces records where Python uses dicts (rule 3).

Alternative, not taken: `monthly.sort.each do |_month, r|` in place of
`monthly.keys.sort.each { |m| r = monthly[m] }`. Both are common; the current form mirrors Python's
`for m in sorted(monthly)` and is not a port artifact.

## 7. TextProcessing: unchanged

Already idiomatic: regexp literals inline (Ruby compiles a literal once, so there is no reason to
hoist it into a constant the way Python precompiles), chained `gsub` with `'\1'` replacements,
`start_with?`, `line[3..]`, `split.size` for a word count, `rindex(" ") || n`.

`slugify` keeps `gsub(/\A-+|-+\z/, "")` for the trim. Rails wrote `parameterize` the same way
through 8.0 (`gsub!` with a leading/trailing separator regexp,
`opt/gems-8b26712bad/gems/activesupport-8.0.3/lib/active_support/inflector/transliterate.rb`).
Rails 8.1 switched to `squeeze!` plus `delete_prefix!`/`delete_suffix!`
(`activesupport-8.1.4.1/.../transliterate.rb`, lines 141 to 150), which is what
`text_processing_strip.rb` does. Both are idiomatic. The regexp states "trim every leading and
trailing dash" on its own, as Python's `strip("-")` does; `delete_prefix`/`delete_suffix` trims one
dash and is correct only because the step before collapsed runs. That made the regexp the one to
keep. `text_processing_tr_s.rb` (`tr_s`) uses a primitive Python lacks and was rejected.

`Performance/ArraySemiInfiniteRangeSlice` flags `line[3..]` and `line[2..]`; that is a false
positive (they are Strings, which have no `drop`).

## 8. SessionSign: `secure_compare` extracted, cookie split at the last `--`

**The constant-time check, extracted into `secure_compare`.**

Before:

```ruby
expected = sign(value)
raise "bad signature" unless digest.bytesize == expected.bytesize && OpenSSL.fixed_length_secure_compare(digest, expected)
```

After:

```ruby
def secure_compare(a, b) = a.bytesize == b.bytesize && OpenSSL.fixed_length_secure_compare(a, b)
...
raise "bad signature" unless secure_compare(digest, sign(value))
```

Reason: the comparison is one named concept, and every Ruby codebase that does this names it
`secure_compare`: `ActiveSupport::SecurityUtils.secure_compare`
(`opt/gems-8b26712bad/gems/activesupport-8.1.4.1/lib/active_support/security_utils.rb`, line 32)
and `Rack::Utils.secure_compare` (`opt/gems-8b26712bad/gems/rack-3.2.0/lib/rack/utils.rb`, line
448) have exactly this body. `ActiveSupport::MessageVerifier` calls it the same way:
`secure_compare(digest, generate_digest(data))`
(`activesupport-8.1.4.1/lib/active_support/message_verifier.rb`, line 374). The original line was
130 characters (`Layout/LineLength`, `Style/IfUnlessModifier`). The steps are identical: the same
length check and the same `fixed_length_secure_compare`, which matches Python's
`hmac.compare_digest` (false on different lengths, constant time otherwise).

Rejected: `OpenSSL.secure_compare(digest, expected)`, the one-call stdlib method. It looks like
the "use the stdlib call" answer, but it hashes both inputs with SHA-256 before comparing, which is
a different algorithm from `hmac.compare_digest`, and its own documentation says to use
`fixed_length_secure_compare` when the lengths are known or not secret
(`opt/ruby-master-fresh/lib/ruby/4.1.0+8/openssl.rb`, lines 26 to 35). A hex HMAC-SHA256 is
always 64 bytes, so its length is not secret. Also rejected: `session_sign_hmac_template.rb`
(keying the HMAC once and `dup`ing it), which is an optimization, not the common spelling; Rails'
`MessageVerifier` calls `OpenSSL::HMAC.hexdigest(@digest, @secret, data)` per message (same file,
line 353), as this file does.

**The cookie split: `cookie.split("--", 2)` became `value, _, digest = cookie.rpartition("--")`.**
This change was made by the coordinator after the review. Splitting at the first `--` breaks when
the base64url payload itself contains `--` or ends in `-`. The reviewer built such a cookie: a
session whose flash is the single character U+03FE encodes to `eyJmbGFzaCI6Is--In0`, which fails
verification with the first-`--` split and verifies with the last. The hex digest never contains
`-`, so the last `--` is always the separator. `rpartition` is how `rack-session` splits its HMAC
cookies: `session_data, _, digest = cookie_data.rpartition('--')`
(`opt/gems-8b26712bad/gems/rack-session-2.1.1/lib/rack/session/cookie.rb`, line 234). Rails 8.1
`MessageVerifier#separator_index_for` finds the separator by counting back the digest length from
the end, the same rule. The Python counterpart is `cookie.rsplit("--", 1)` (Django's
`Signer.unsign`). On this data the checksum is unchanged (3114018251): no payload contains `--`
or ends in `-`. The bug was pre-existing on both sides.

Kept: `Base64.urlsafe_encode64(..., padding: false)` and `urlsafe_decode64` (the stdlib's base64url;
it needs no manual padding, unlike Python's). Note that `base64` is a bundled gem since Ruby 3.4
rather than a default library; it still ships with Ruby.

## RuboCop offenses left after the changes, and why

Excluding the ignored house-style cops listed above:

- `Lint/AmbiguousOperatorPrecedence` in `Rng#int` and `mix`: shared helpers, and `a * b + c` needs
  no parentheses for any reader.
- `Lint/PercentStringArray` on `WORDS`: false positive; the quotes in `"beta"` are data, chosen to
  exercise HTML escaping.
- `Layout/LineLength` (the request body line) and `Layout/LineEndStringConcatenationIndentation`
  (a post line): setup data, not timed.
- `Style/NumericPredicate` (`rng.int(10) == 0` in OrmHydrate setup): the style guide says numeric
  comparisons are fine (rubystyle.guide/#predicate-methods).
- `Performance/ArraySemiInfiniteRangeSlice` (three places): a speed cop, and a false positive on the
  two Strings.
- `Style/FormatStringToken` on the new `price` and the existing setup `format` calls: discussed
  under HtmlRender.

## Checksum verification

One short run per workload per mode (`harness.rb NAME 2 1`, two iterations of one run), compared
with `EXPECTED` in `web/ruby/variants/check.rb`. Also checked by hand: `secure_compare("ab",
"abc")` is false without raising, and `price(5)` is `"0.05"`. The table is from before the
`rpartition` change. After it, SessionSign was rerun once per mode (`harness.rb SessionSign 1 1`)
and gives 3114018251 in the interpreter, `--yjit` and `--zjit`; `router_single_match.rb` loaded
with `-r` gives Router 3339975284 in all three modes.

```
ruby 4.1.0dev (2026-12-21T19:49:49Z master 8b26712bad) +PRISM [arm64-darwin25]
ok   interp  JsonApi          checksum=26697224    expected=26697224
ok   interp  HtmlRender       checksum=46331       expected=46331
ok   interp  Router           checksum=3339975284  expected=3339975284
ok   interp  RequestParse     checksum=3910933858  expected=3910933858
ok   interp  OrmHydrate       checksum=934668398   expected=934668398
ok   interp  ReportAggregate  checksum=855153012   expected=855153012
ok   interp  TextProcessing   checksum=123286811   expected=123286811
ok   interp  SessionSign      checksum=3114018251  expected=3114018251
ok   --yjit  JsonApi          checksum=26697224    expected=26697224
ok   --yjit  HtmlRender       checksum=46331       expected=46331
ok   --yjit  Router           checksum=3339975284  expected=3339975284
ok   --yjit  RequestParse     checksum=3910933858  expected=3910933858
ok   --yjit  OrmHydrate       checksum=934668398   expected=934668398
ok   --yjit  ReportAggregate  checksum=855153012   expected=855153012
ok   --yjit  TextProcessing   checksum=123286811   expected=123286811
ok   --yjit  SessionSign      checksum=3114018251  expected=3114018251
ok   --zjit  JsonApi          checksum=26697224    expected=26697224
ok   --zjit  HtmlRender       checksum=46331       expected=46331
ok   --zjit  Router           checksum=3339975284  expected=3339975284
ok   --zjit  RequestParse     checksum=3910933858  expected=3910933858
ok   --zjit  OrmHydrate       checksum=934668398   expected=934668398
ok   --zjit  ReportAggregate  checksum=855153012   expected=855153012
ok   --zjit  TextProcessing   checksum=123286811   expected=123286811
ok   --zjit  SessionSign      checksum=3114018251  expected=3114018251
```

## Open questions

- Router: Form A (`index { match? }` then `match`, in `workloads.rb`) or Form B (the single-match
  `match` method, in `router_single_match.rb`). Form A matches the winning regexp twice where
  Python matches once; Form B does the same work as Python. Decided December 24: neither; `find`
  over route objects (last section).
- The SessionSign comparison: kept as the bytesize check plus `fixed_length_secure_compare` (Rails
  and Rack), rather than `OpenSSL.secure_compare` (the stdlib's single call, which adds two
  SHA-256 digests). A reviewer who reads rule 4 strictly could argue for the latter.
- Whether the Python audit adopts `sum(...)` for JsonApi and the same unpacking choices: the
  two audits ran independently, so the pair should be compared before publishing.

## Router as published, December 24, 2026: `find` over route objects

The published form is neither A nor B. Each route is a `Route = Data.define(:index, :regexp)`
value, and `run` finds the first route whose regexp matches, then reads its params:

```ruby
route = @routes.find { |r| r.regexp.match?(path) }
params = route ? route.regexp.match(path).named_captures : {}
acc = Workloads.mix(acc, route ? route.index + 1 : 0)
```

- Why the stored index is fine after all: Rails routes carry their position too.
  `Journey::Routes#add_route` builds each route with `mapping.make_route name, routes.length`, so
  `Journey::Route#precedence` is the route's position, and `Journey::Router` sorts candidates by
  it (`a.precedence <=> b.precedence`, `router.rb` line 62, actionpack 8.1.4.1). The earlier
  objection ("a field that exists only for the checksum") does not hold for a router.
- Why `find` rather than `index`: `find` is Ruby's method for "the first element that matches",
  and with route objects it returns the route itself. Under YJIT and ZJIT, `Array#find` is Ruby
  code in 4.1 and is compiled together with its block; `Array#index` with a block is a C function
  that calls the block for each element. We chose the form for its idiom; the speed difference is
  stated so readers can see it.
- It still matches the winning regexp twice (`match?`, then `match`), like Form A. This is stated
  next to the results.
- Python got the same change: `Route(NamedTuple)` with `index` and `regex`, and the `match` method
  loops over routes (python/NOTES.md, December 24 section).
- `router_single_match.rb` was updated to the route objects, so it still runs as the single-match
  comparison.
- Checksum 3339975284 on the interpreter, YJIT and ZJIT (default and PGO builds), and on CPython
  with the JIT off and on, free-threaded and tail-call.

Router rounds `router-find-1` and `router-find-2` (`research/patch-bench/out/router-find.log`,
load 5.4 to 6.5), ms per iteration, round 1 / round 2:

| | ms |
|---|---|
| Ruby default build, ZJIT | 120.9 / 125.1 |
| Ruby default build, YJIT | 125.4 / 125.2 |
| Ruby PGO, ZJIT | 97.3 / 97.9 |
| Ruby PGO, YJIT | 102.9 / 102.0 |
| Ruby PGO, single-match `match` method, ZJIT | 113.0 / 112.5 |
| Ruby PGO, single-match `match` method, YJIT | 118.9 / 131.5 |
| Python fastest (`python-3.16a-jit-mimalloc`) | 183.8 / 180.9 |

For comparison, Form A (`index` over `[pattern, regexp]` pairs) ran 173 ms on the default build
and 126 on PGO in `idiomatic-web-1` and `-2`.
