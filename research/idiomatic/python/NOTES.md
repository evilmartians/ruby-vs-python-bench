# Idiomatic Python audit of the 8 web workloads

`workloads.py` here is `web/python/workloads.py` with the changes below; `workloads.diff` is the unified diff. `harness.py` is an unchanged copy, so `python3 research/idiomatic/python/harness.py Router 1 1` runs this version.

The test for every line was: what would an experienced Python developer write first, in production code, for clarity? No timings were run or read. Algorithms, data, first-match rules and order are unchanged, and the order rows stay dicts, as Ruby's stay hashes.

References to the CPython standard library point at `opt/python-main/lib/python3.16/`. References to Django and Flask are to their current main branches. I cited them from memory; `research/idiomatic/REVIEW.md` later checked them against `main`, and the line numbers below come from that review.

## Summary

| Workload | Result |
|---|---|
| JsonApi | unchanged |
| HtmlRender | 2 changes: drop the `h = html.escape` alias; nested conditional expression becomes `if`/`elif`/`else` |
| Router | 2 changes: first-match loop moves into a `match()` method with early return; route regex built with a `re.sub` template string instead of a lambda |
| RequestParse | 1 change: request line split with `split()` instead of `split(" ")` |
| OrmHydrate | 1 change, setup only: `%` formatting becomes an f-string |
| ReportAggregate | 1 change: `os_` renamed to `orders` |
| TextProcessing | 1 change: `rfind` plus `-1` check becomes `rsplit(" ", 1)[0]` |
| SessionSign | 2 changes: cookie split at the last `--` with `rsplit("--", 1)`; setup `%` formatting becomes an f-string |

## 1. JsonApi: unchanged

- `json.dumps(self.orders, separators=(",", ":"))`: compact separators are what a JSON API sends. Flask's default provider adds exactly this argument outside debug mode (`src/flask/json/provider.py`, `DefaultJSONProvider.response`). It also has to match Ruby's `JSON.generate`, since `len(body)` is in the checksum.
- The nested `for` loops with `total +=` stay, because they read top to bottom and are what most Python developers write for a nested total. Two alternatives, rejected on readability:
  - `sum(item["qty"] * item["price_cents"] for order in json.loads(body) for item in order["items"])`: one generator with two `for` clauses. The Google Python Style Guide forbids this form ("multiple for clauses or filter expressions are not permitted", section 2.7.4).
  - `sum(sum(item["qty"] * item["price_cents"] for item in order["items"]) for order in json.loads(body))`: the direct counterpart of Ruby's nested `sum`. It has one clause per generator, so the Google rule allows it. Nested `sum` over generators is uncommon in Python and harder to read than two loops; in Ruby `sum` with a block is the everyday form, so the two languages differ here.

## 2. HtmlRender: 2 changes

**`h = html.escape` alias removed; calls are `html.escape(...)`.**
- Before: `h = html.escape` at the top of `run`, then `h(p["name"])`.
- After: `html.escape(p["name"])`.
- Reason: a one-letter local alias of a library function reads as a port of the Rails `h` helper, or as the CPython local-lookup speed trick. Production Python calls the function by its name; this file already does so in `TextProcessing.markdown` (`html.escape(text)`), so the module now uses one spelling. PEP 20: "Explicit is better than implicit." `from html import escape` would be equally idiomatic (Django writes `from django.utils.html import escape`); I kept `import html` because the module already imports it that way.

**Nested conditional expression becomes `if`/`elif`/`else`.**
- Before: `css = "sold-out" if p["stock"] == 0 else "low" if p["stock"] < 5 else "ok"`
- After: a three-branch `if`/`elif`/`else` assigning `css`.
- Reason: a chained conditional expression is legal, but reviewers routinely ask for it to be unrolled. The Google Python Style Guide allows conditional expressions "for simple cases" only (section 2.11), and adds "Use a complete if statement when things get more complicated" (section 2.11.4). PEP 308 motivates the expression as a fix for the two-way `and`/`or` idiom and says nothing either way about chaining; reading it as "not meant for multi-way branching" is my inference. Ruby's version is now a multi-line `case` (`when 0`, `when ...5`, `else`), so both languages use their plain multi-branch form.
- Alternative rejected: a small helper like `stock_class(stock)`. Fine, but more structure than three lines need.

Also split the long second `buf.append` f-string across two adjacent literals to keep the line readable. Same string.

Left as is:
- The list of parts plus `"".join(buf)`: the standard way to build a string in Python (PEP 8, "Programming Recommendations", recommends `''.join()` over `+=` in loops).
- The inner `for t in p["tags"]: buf.append(...)`: ruff's PERF401 would suggest `buf.extend(...)` with a generator. That rule is a performance lint, and in a template the uniform sequence of `append` calls reads more clearly.
- `@staticmethod` `price` and `truncate`: class-scoped helpers like these are common. The Google style guide prefers module-level functions over staticmethods; listed as an alternative, not applied, since both are widespread.
- `f"{cents // 100}.{cents % 100:02d}"`: a format spec is the idiom for zero padding. `dollars, cents = divmod(cents, 100)` is an alternative of equal standing.

## 3. Router: 2 changes

**First-match search moves into a method with early return.**
- Before: in `run`, `index = -1; params = {}`, a `for` over `enumerate(self.routes)`, assign both and `break` on a match.
- After:
  ```python
  def match(self, path):
      for index, (_, regex) in enumerate(self.routes):
          if m := regex.fullmatch(path):
              return index, m.groupdict()
      return -1, {}
  ```
  and `index, params = self.match(path)` in `run`.
- Reason: sentinel variables set before a loop and overwritten before `break` are the C-style shape Python developers refactor into a function that returns from inside the loop. It is how Django resolves URLs: `URLResolver.resolve` in `django/urls/resolvers.py` loops over its patterns and returns the first match, raising `Resolver404` after the loop. On the Ruby side, the audited code currently finds the route with `index { |_, re| re.match?(path) }` and then runs `match` on the winner to read its params; a single-match alternative (a `match` method with early return, the same shape as this one) is still under consideration. The walrus in `if m := regex.fullmatch(path):` is the motivating example of PEP 572 (`if (match := pattern.search(data)) is not None:`).
- Same algorithm: routes are tried in order, the first full match wins, a miss is index `-1` with no params.
- Alternatives rejected: `for ... else` (idiomatic but less widely understood, and still needs the sentinel pair); `next(((i, m) for ...), None)` (a generator over a walrus is harder to read than four lines).
- `v` renamed to `value` in the params loop. Minor; the loop body is the same.

**Route regex built with a template string.**
- Before: `re.sub(r":(\w+)", lambda m: f"(?P<{m[1]}>[^/]+)", pat)`
- After: `re.sub(r":(\w+)", r"(?P<\1>[^/]+)", pat)`
- Reason: `re.sub` takes a replacement template with group references; a function is for replacements a template cannot express (Python docs, `re.sub`: "If repl is a function, it is called for every non-overlapping occurrence"). The lambda mirrors Ruby's block. Setup only, not in the timed `run`. The second `re.sub` in setup keeps its lambda, because it has to call `rng` per match.

Alternative, optional and not applied: build `self.routes` with a list comprehension, `[(pat, re.compile(re.sub(r":(\w+)", r"(?P<\1>[^/]+)", pat))) for pat in patterns]`, the counterpart of Ruby's `map`. REVIEW.md suggested it. Setup only; the two-line loop body is easier to scan, so I left the loop.

Left as is: `fullmatch` (the Python spelling of `\A...\z`), the `(pattern, regex)` tuples (same shape as Ruby's pairs; a `Route` namedtuple would be justified in a larger router but adds nothing here), and `patterns[i] if i < len(patterns) else ...` (the direct counterpart of Ruby's `patterns[i] || ...`).

## 4. RequestParse: 1 change

**Request line split on whitespace.**
- Before: `_method, target, _version = lines[0].split(" ")`
- After: `_method, target, _version = lines[0].split()`
- Reason: CPython's own request-line parser writes `words = requestline.split()` (`http/server.py`, line 312). It also matches Ruby, whose `split` (with or without `" "`) splits on runs of whitespace, where Python's `split(" ")` splits on each single space. Same output on all 300 requests. Found by REVIEW.md, applied by the coordinator.

Left as is:
- `raw.split("\r\n\r\n", 1)`, `target.split("?", 1)`: the standard library splits a request target exactly this way (`wsgiref/simple_server.py`, line 80: `path,query = self.path.split('?',1)`). `str.partition` is an equally common alternative.
- `urllib.parse.parse_qsl(..., keep_blank_values=True)`: the stdlib call for query strings and form bodies.
- Cookies by hand-splitting on `;` and `=`: Django parses request cookies this way (`django/http/cookie.py`, `parse_cookie`), after moving off `http.cookies.SimpleCookie` because it rejects real-world cookies. `SimpleCookie` rejected for the same reason, and its `Morsel` objects are a different data shape from Ruby's hash.
- Headers by hand-splitting each line: rejected `http.client.parse_headers`, which `http/server.py` uses (line 384). It reads from a binary file object and runs the `email` feed parser into an `email.message.Message`, a different algorithm and data shape from the Ruby side's split into a hash. Over a string already in memory, splitting lines is what an application developer writes.
- `params + form`: list concatenation is clearer than `itertools.chain` for two short lists.

## 5. OrmHydrate: 1 change (setup only)

**`%` formatting becomes an f-string.**
- Before: `"2026-%02d-%02d %02d:%02d:%02d" % (1 + rng.int(12), ...)`
- After: `f"2026-{1 + rng.int(12):02d}-{1 + rng.int(28):02d} {rng.int(24):02d}:..."`
- Reason: printf-style `%` formatting is flagged by ruff UP031 (pyupgrade); f-strings are the modern default (PEP 498). Arguments are still evaluated left to right, so the generated rows are identical (checked: `OrmHydrate().rows` equal between both versions).

Left as is:
- `User` at module level rather than nested in `OrmHydrate`: nested classes are unusual in Python; module level is the norm.
- `self.errors.setdefault("email", []).append(...)`: Django builds validation error dicts with this exact call (`django/core/exceptions.py`, `ValidationError.update_error_dict`). `defaultdict(list)` is the alternative; `setdefault` keeps `errors` a plain dict.
- `datetime.fromisoformat(row[6])`: Django's `parse_datetime` tries `datetime.datetime.fromisoformat` first (`django/utils/dateparse.py`). Ruby builds a UTC `Time`; Python's value is naive. Day and hour are the same either way, so I left it rather than add `.replace(tzinfo=timezone.utc)`.
- `13 <= self.age <= 120`, `self.role not in ROLES`, compiled `EMAIL` with `fullmatch`: idiomatic as written.
- `1 if valid else 0`: explicit; `int(valid)` is an equal alternative.

## 6. ReportAggregate: 1 change

**`os_` renamed to `orders`.**
- Before: `for month, os_ in groups.items():`
- After: `for month, orders in groups.items():`
- Reason: PEP 8's trailing underscore convention is for names that clash with a keyword. Here it dodges the `os` module name, which is not even imported. `orders` says what the list holds.

Left as is:
- `[o for o in self.orders if o["status"] == "paid"]`, `defaultdict(int)` for sums, `defaultdict(list)` for grouping: the documented idioms (Python docs, `collections.defaultdict` examples).
- `sorted(by_customer.items(), key=lambda kv: (-kv[1], kv[0]))[:20]`: the more common way to take a top N in production code. `heapq.nsmallest(20, ...)` (in `research/python_counterparts/`) is the listed alternative; the `heapq` docs present `nsmallest` as a tool for small n and point to `sorted()` otherwise; in application code `sorted(...)[:20]` is what reviewers expect to see.
- `collections.Counter` with `most_common(20)` rejected: it breaks ties by insertion order, while the workload's rule is ascending customer id. Counter is also meant for counts, not sums of cents.
- `sum(1 for o in ... if ...)`: the common counting idiom.
- Order rows stay dicts (rule 3); the slots dataclass counterpart is not used.

## 7. TextProcessing: 1 change

**Excerpt cut at the last space with `rsplit`.**
- Before:
  ```python
  cut = text[:n]
  i = cut.rfind(" ")
  return f"{cut[:n if i == -1 else i]}..."
  ```
- After: `return f"{text[:n].rsplit(' ', 1)[0]}..."`
- Reason: `rfind` with a `-1` sentinel check is the shape of Ruby's `rindex(" ") || n`. "Everything before the last separator" is `rsplit(sep, 1)[0]` in Python, and the stdlib writes it that way (`importlib/_bootstrap_external.py`, line 741: `filename.rsplit('.', 1)[0]`). When there is no space it returns the whole cut, which is what the old code did. Checked equal to the old function on every post at several widths.
- Alternatives rejected: `rpartition(" ")[0]` (returns `""` when there is no space, so it changes the result); `textwrap.shorten` (collapses the newlines between lines into spaces and counts the placeholder inside the width, so it produces different text).

Left as is: compiled class-level regexes; `slugify` as `SLUG.sub("-", s.lower()).strip("-")` (Django's `slugify` in `django/utils/text.py` also ends with `.strip("-_")`); the three `sub` calls in `inline`; the `if`/`elif`/`else` loop in `markdown` with `"\n".join(out)`; `len(post["body"].split())`.

## 8. SessionSign: 2 changes

**Cookie split at the last `--`.**
- Before: `value, digest = cookie.split("--", 1)`
- After: `value, digest = cookie.rsplit("--", 1)`
- Reason: base64url can contain `-`, so a payload can contain `--` or end in `-`, and splitting at the first `--` then fails verification. The hex digest never contains `-`, so the last `--` is always the separator. Django's `Signer.unsign` writes `value, sig = signed_value.rsplit(self.sep, 1)` (`django/core/signing.py`, line 250). The Ruby side moves to `rpartition("--")` with it. No payload in this data contains `--` or ends in `-`, so the checksum is unchanged. Applied by the coordinator after REVIEW.md.

**`%` formatting becomes an f-string.**
- Before: `"%08x%08x" % (rng.int(1 << 30), rng.int(1 << 30))`
- After: `f"{rng.int(1 << 30):08x}{rng.int(1 << 30):08x}"`
- Reason: ruff UP031, as in OrmHydrate. Evaluated left to right; `SessionSign().sessions` checked equal.

Left as is:
- `hmac.new(key, msg, hashlib.sha256).hexdigest()`: the documented constructor. `hmac.digest()` (in `research/python_counterparts/`) is the fast one-shot API, rejected because it returns bytes and needs a hex step, and because `hmac.new` is what most code writes.
- `base64.urlsafe_b64encode(payload).rstrip(b"=")` and decoding with `"=" * (-len(value) % 4)` padding: Django's signing module does the same (`django/core/signing.py`, `b64_encode` and `b64_decode`). Django's `b64_encode` uses `.strip(b"=")`; on base64 output the two are equivalent, since `=` appears only at the end.
- `hmac.compare_digest`: the stdlib constant-time compare.
- `json.dumps(..., separators=(",", ":"))`: compact JSON, and it matches Ruby's `JSON.generate` (cookie length is in the checksum).

## Shared helpers (not workloads)

Left as is: `Rng`, `mix`, `sentence`, and the word lists. `Rng.int` shadows a builtin name as a method (ruff A003 territory), but it is shared with Ruby's `Rng#int` and with every setup call; renaming it is out of scope.

## Checksum verification

One short run per workload (`harness.py NAME 2 1`, two iterations), from the repo root, against `EXPECTED` in `web/ruby/variants/check.rb`. CPython main `096bd53` (`opt/python-main`) with the JIT off and on, and the free-threaded build (`opt/python-main-ft`, `PYTHON_GIL=0`). Re-run after the RequestParse `split()` and SessionSign `rsplit` changes; the output below is from that run.

```
ok   cpython    JsonApi          checksum=26697224 expected=26697224
ok   cpython    HtmlRender       checksum=46331 expected=46331
ok   cpython    Router           checksum=3339975284 expected=3339975284
ok   cpython    RequestParse     checksum=3910933858 expected=3910933858
ok   cpython    OrmHydrate       checksum=934668398 expected=934668398
ok   cpython    ReportAggregate  checksum=855153012 expected=855153012
ok   cpython    TextProcessing   checksum=123286811 expected=123286811
ok   cpython    SessionSign      checksum=3114018251 expected=3114018251
ok   cpython-jit JsonApi          checksum=26697224 expected=26697224
ok   cpython-jit HtmlRender       checksum=46331 expected=46331
ok   cpython-jit Router           checksum=3339975284 expected=3339975284
ok   cpython-jit RequestParse     checksum=3910933858 expected=3910933858
ok   cpython-jit OrmHydrate       checksum=934668398 expected=934668398
ok   cpython-jit ReportAggregate  checksum=855153012 expected=855153012
ok   cpython-jit TextProcessing   checksum=123286811 expected=123286811
ok   cpython-jit SessionSign      checksum=3114018251 expected=3114018251
ok   cpython-ft JsonApi          checksum=26697224 expected=26697224
ok   cpython-ft HtmlRender       checksum=46331 expected=46331
ok   cpython-ft Router           checksum=3339975284 expected=3339975284
ok   cpython-ft RequestParse     checksum=3910933858 expected=3910933858
ok   cpython-ft OrmHydrate       checksum=934668398 expected=934668398
ok   cpython-ft ReportAggregate  checksum=855153012 expected=855153012
ok   cpython-ft TextProcessing   checksum=123286811 expected=123286811
ok   cpython-ft SessionSign      checksum=3114018251 expected=3114018251
```

Also checked directly, old module against new: `OrmHydrate().rows`, `SessionSign().sessions`, the compiled route patterns and `Router().paths` are equal, and `excerpt` returns the same string for every post at widths 5, 50, 140 and 400.

## Router route objects, December 24, 2026

Ruby's Router now stores each route as `Route = Data.define(:index, :regexp)` and finds it with
`Array#find` (ruby/NOTES.md, December 24 section). Python gets the same data shape:

```python
class Route(NamedTuple):
    index: int
    regex: re.Pattern

def match(self, path):
    for route in self.routes:
        if m := route.regex.fullmatch(path):
            return route.index, m.groupdict()
    return -1, {}
```

- `NamedTuple` is the standard library's small immutable record, the counterpart of Ruby's `Data`;
  a frozen dataclass would do equally well. Setup builds the routes with `enumerate`, so each
  carries its position, as Rails routes do (`Journey::Route#precedence`).
- The `match` method keeps its early return: each tried route is matched once with `fullmatch`.
- Checksum 3339975284 with the JIT off and on, free-threaded and tail-call builds.
- Router, fastest Python config (`python-3.16a-jit-mimalloc`): 183.8 / 180.9 ms in rounds
  `router-find-1` and `-2` (load 5.4 to 6.5), against 179.4 ms with tuples in `idiomatic-web-1`
  and `-2` (load 2 to 4).

This supersedes "Left as is: ... the `(pattern, regex)` tuples" in section 3.
