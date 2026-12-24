# String#gsub: set $~ from the last match instead of searching again

After its loop, `str_gsub` calls `rb_pat_search0(pat, str, last, 1, &match)`. This runs the regexp again from the start of the last match, only to set `$~`. For a string with one match, that is the third search in the call: the match, the failed search after it, and this one.

With a Regexp pattern, in STR mode (a String replacement) and in FAST_MAP mode (a Hash replacement with no default proc), no Ruby code runs between the searches. Every search reuses `match`, and the final failed search does not touch it. So `match` still holds the last match, with a frozen copy of the receiver as its string. This patch sets `$~` to it with `rb_backref_set(match)` and skips the search.

Block mode, and Hash mode with a default proc or non-String values, keep the search, because Ruby code inside them can read or replace `$~`. String patterns are unchanged.

### Real callers

- [`Mail::Field#unfold`](https://github.com/mikel/mail/blob/d645d7b5b7d03218b0bc8971ef041c991a63f5f7/lib/mail/field.rb#L309-L311) runs `gsub(UNFOLD_WS, '\1')` once per header field.
- [`Date._parse`](https://github.com/ruby/date/blob/fb2be88e991ae12978315d2ea0828586a3bc75aa/ext/date/date_parse.c#L2203-L2216) runs one `gsub!` with a String replacement on every `Date.parse`, `Time.parse` and `Time.zone.parse`.
- Rack decodes every query parameter through [`URI.decode_www_form_component`](https://github.com/ruby/uri/blob/507e59c5f366933144366ed6c6fa8231bfeb8a64/lib/uri/common.rb#L465), a `gsub` with a Hash (FAST_MAP).
- [`HexaPDF::Serializer#serialize_string`](https://github.com/gettalong/hexapdf/blob/dd1c5d10196949981f8243fba91366b447c86c72/lib/hexapdf/serializer.rb#L290) runs `gsub!` with a Hash for every PDF string.

`string_gsub_real_callers.yml`, attached to this PR, holds the first three shapes and three more (Rails' `Inflector#underscore` and `simple_format`, Redmine's textile footnotes). The patch doesn't add it to `benchmark/`; it adds four short-line and tag-strip cases to `benchmark/string_gsub.yml`.

Several ruby-bench headline benchmarks reach this path. Calls per iteration: `hexapdf` about 71,000, `railsbench` about 6,000, `mail` about 4,750, `lobsters` about 4,100, `liquid-render` about 2,080, `sequel` 2,000.

### Numbers

benchmark-driver, patched i/s over master i/s, median of 5 runs. `-O3` builds of master 8b26712bad with and without this change, macOS arm64 (M2 Pro). Other work shared the machine: each run started once the 1-minute load average had stayed under 3 for a minute, and it read 1.5 to 4.3 at the starts.

| `benchmark/string_gsub.yml` | interpreter | YJIT | ZJIT |
|---|---:|---:|---:|
| `template_backref_short_lines` (new) | 1.28x | 1.29x | 1.31x |
| `template_two_backrefs_short_lines` (new) | 1.25x | 1.34x | 1.43x |
| `static_replacement_short_lines` (new) | 1.47x | 1.41x | 1.41x |
| `strip_tags` (new; one 11 KB string) | 0.99x | 0.98x | 0.99x |
| `gsub_no_match_shared`, `sub_no_match_shared`, `escape`, `escape_bin`, `escape_utf8`, `escape_utf8_bin` (existing) | 0.95x to 1.05x | 1.00x to 1.03x | 0.99x to 1.05x |

The existing cases run one long string, or none matches, so one search fewer per call is lost in the noise.

| `string_gsub_real_callers.yml` | interpreter | YJIT | ZJIT |
|---|---:|---:|---:|
| `Mail::Field#unfold`, the 8 folded header values | 1.28x | 1.23x | 1.23x |
| `Mail::Field#unfold`, all 21 values | 1.17x | 1.18x | 1.23x |
| `Date._parse`'s `gsub!` | 1.21x | 1.19x | 1.21x |
| `Inflector#underscore` | 1.33x | 1.33x | 1.40x |
| `simple_format` | 1.07x | 1.07x | 1.08x |
| Redmine footnote references | 1.15x | 1.16x | 1.10x |
| Rack `decode_www_form_component` (Hash) | 1.18x | 1.16x | 1.15x |

ruby-bench headline benchmarks, master 8b26712bad against master with this patch. Each benchmark ran under its own harness (10 warm-up and 20 measured iterations; not `run_benchmarks.rb --headline`), two rounds, December 23. Ratios are master's mean time over the patched build's, round 1 / round 2:

| Benchmark | interpreter | YJIT | ZJIT |
|---|---:|---:|---:|
| hexapdf | 1.01 / 1.00 | 1.00 / 1.00 | 0.99 / 0.99 |
| railsbench | 0.99 / 1.01 | 0.98 / 0.65 | 0.99 / 0.95 |
| mail | 0.97 / 0.99 | 1.02 / 0.99 | 1.11 / 1.23 |
| lobsters | 1.02 / 1.09 | 1.03 / 0.98 | 1.00 / 0.99 |
| liquid-render | 1.01 / 0.95 | 1.00 / 1.01 | 1.00 / 1.03 |
| sequel | 1.03 / 0.93 | 1.16 / 1.05 | 1.02 / 1.00 |

No measurable change in either direction. Round 1 sits within 0.97 to 1.03 except two benchmarks whose iterations take 24 to 42 ms, timed to 1 ms (mail under ZJIT, sequel under YJIT). Round 2 ran under load, with iterations up to 1.6x longer than round 1's, and its outliers go both ways (railsbench YJIT 0.65, mail ZJIT 1.23). Outputs: `research/patch-bench/out/headline-rest/p4-*`.

Supplementary: on a Markdown-style text renderer, about 3,600 of the 18,162 successful `onig_search` calls per run were this closing search (call counts from an instrumented build).

### Behaviour changes

- A `/.../n` regexp against a non-7-bit, non-binary string prints the "historical binary regexp match" warning once per search. The closing search is gone, so each call prints one warning fewer.
- `$~` after the call is the same object with the same contents as on master.

### Tests

`test_gsub_last_match` in `test/ruby/test_string.rb` checks `$~` after `gsub` and `gsub!`: its contents and string, that the string is frozen, `nil` after no match, Hash mode, and that a MatchData already handed out is left alone. It passes on master too.

On master with only this change: `test_string`, `test_regexp`, `test_m17n` and `test_m17n_comb`, 1,005 tests, 0 failures, in the interpreter, with `--yjit` and with `--zjit`; `btest` passes in all three modes. A differential script of 18,674 `gsub`, `gsub!`, `sub`, Hash and block cases (17 receivers in six encodings, 18 patterns, 19 templates) prints the same results and `$~` fields as master in all three modes. The only difference is the warning count: 403 "historical binary regexp match" warnings against master's 507.

---

## Later parts of the series (outlines, not for this PR)

Each part depends on the one before it unless noted. Hunk names refer to the current combined patch.

**Part 2: search into a MatchData private to the call.** In STR mode with a Regexp, the searches stop reading and writing `$~`. The first search allocates a MatchData with no string, which stays hidden from `ObjectSpace`. At the end the MatchData gets a frozen copy of the receiver and becomes `$~`, once. This removes the per-match copy of the receiver for templates with a backreference, and the `$~` set and clear on every search.
- Behaviour change: when a search raises (`Regexp::TimeoutError`, or `Thread#raise`, a signal or `Timeout.timeout` at Onigmo's interrupt check), `$~` keeps the value it had before the call. On master it holds the last match found before the raise.
- Behaviour change: `$~` after a call that matched is a new MatchData. Only `ObjectSpace` can tell.
- Hunks: `reg_search_set_match` with `touch_backref`, `rb_reg_search_quiet` and `rb_match_set_backref_str` in `re.c` and `internal/re.h`; in `str_gsub`, `quiet`, `need_backref_str = 0`, the `TMPL_VAL` branch, `GSUB_SEARCH`, `rb_backref_set(Qnil)` after no match, and `rb_match_set_backref_str` in the closing block.
- Tests: `test_gsub_last_match_after_timeout`, `test_gsub_incomplete_match_not_visible` (another thread walks `ObjectSpace`), `test_gsub_incomplete_match_not_shared_through_lambda` (the Bug #17507 shape). The two thread tests run a 0.5 s search and `omit` themselves when no thread switch happened. Expect a request to make them deterministic.
- Related: #20126 documents that interrupts run in the middle of a match. #15754 has to answer the same `$~` question.

**Part 3: expand templates into the result buffer.** `do_regsub` takes an optional destination, so a template with backreferences no longer builds a String per match. Applies when both encodings are ASCII-compatible and the template's encoding is the receiver's or the template is 7-bit. Independent of part 2.
- Hunks: the `val` parameter of `do_regsub`, `rb_reg_regsub_match_append` (`re.c`, `internal/re.h`), `TMPL_DIRECT` and the `UNDEF_P(val)` append in `str_gsub`.
- Test: `test_gsub_template_pieces` (`\0`, `` \` ``, `\'`, `\\`, `\k<name>`, non-ASCII, binary, US-ASCII and incompatible templates).

**Part 4: pass on known 7-bit code ranges.** Pieces copied from a 7-bit receiver, and literal pieces of a 7-bit template, are appended as 7-bit instead of being scanned again.
- Hunks: `STR_PIECE_CR` and `CAT_STR_PIECE` in `str_gsub` (overlaps draft #16987), `str_cr`, `src_cr`, `CAT_STR` and `CAT_SRC` in `do_regsub`, and the internal helper `rb_str_buf_cat_enc_cr` (`string.c`, `internal/string.h`, hidden visibility).

**Part 5: skip appending an empty replacement.** The `RSTRING_LEN(val)` check in `str_gsub`. One line, could go with part 4.

**Possible later part: `sub!`.** Rails' `Inflector#apply_inflections` calls `sub!` with templates such as `'\1ies'` more often than every `gsub` in the Rails benchmarks together (17,640 calls per iteration in `lobsters`). Part 3 would carry over to `str_sub_bang`.

Supplementary, for the whole series: instructions retired per iteration on the new `benchmark/string_gsub.yml` cases drop 37% to 46% for short lines with a template or a static replacement, 17% for a tag strip on one 11 KB string, and 3% for a Hash replacement. A differential of 18,670 `gsub`, `gsub!`, `sub`, Hash and block cases (17 receivers in six encodings, 18 patterns, 19 templates) prints the same results and `$~` fields as master, except for the warning count.
