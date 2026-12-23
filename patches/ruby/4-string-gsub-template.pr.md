# String#gsub: set $~ from the last match instead of searching again

After its loop, `str_gsub` calls `rb_pat_search0(pat, str, last, 1, &match)`. This runs the regexp again from the start of the last match, only to set `$~`. For a string with one match, that is the third search in the call: the match, the failed search after it, and this one.

With a Regexp pattern, in STR mode (a String replacement) and in FAST_MAP mode (a Hash replacement with no default proc), no Ruby code runs between the searches. Every search reuses `match`, and the final failed search does not touch it. So `match` still holds the last match, with a frozen copy of the receiver as its string. This patch sets `$~` to it with `rb_backref_set(match)` and skips the search.

Block mode, and Hash mode with a default proc or non-String values, keep the search, because Ruby code inside them can read or replace `$~`. String patterns are unchanged.

### Real callers

- [`Mail::Field#unfold`](https://github.com/mikel/mail/blob/d645d7b5b7d03218b0bc8971ef041c991a63f5f7/lib/mail/field.rb#L309-L311) runs `gsub(UNFOLD_WS, '\1')` once per header field.
- [`Date._parse`](https://github.com/ruby/date/blob/fb2be88e991ae12978315d2ea0828586a3bc75aa/ext/date/date_parse.c#L2203-L2216) runs one `gsub!` with a String replacement on every `Date.parse`, `Time.parse` and `Time.zone.parse`.
- Rack decodes every query parameter through [`URI.decode_www_form_component`](https://github.com/ruby/uri/blob/507e59c5f366933144366ed6c6fa8231bfeb8a64/lib/uri/common.rb#L465), a `gsub` with a Hash (FAST_MAP).
- [`HexaPDF::Serializer#serialize_string`](https://github.com/gettalong/hexapdf/blob/dd1c5d10196949981f8243fba91366b447c86c72/lib/hexapdf/serializer.rb#L290) runs `gsub!` with a Hash for every PDF string.

Several ruby-bench headline benchmarks reach this path. Calls per iteration: `hexapdf` about 71,000, `railsbench` about 6,000, `mail` about 4,750, `lobsters` about 4,100, `liquid-render` about 2,080, `sequel` 2,000.

### Numbers

[TO MEASURE: benchmark-driver benchmark/string_gsub.yml, master vs patched, interpreter/YJIT/ZJIT]

[TO MEASURE: benchmark-driver string_gsub_real_callers.yml, master vs patched, interpreter/YJIT/ZJIT]

[TO MEASURE: ruby-bench --headline hexapdf, railsbench, mail, lobsters, liquid-render, sequel, master vs patched, interpreter/YJIT/ZJIT]

Supplementary: on a Markdown-style text renderer, about 3,600 of the 18,162 successful `onig_search` calls per run were this closing search (call counts from an instrumented build).

### Behaviour changes

- A `/.../n` regexp against a non-7-bit, non-binary string prints the "historical binary regexp match" warning once per search. The closing search is gone, so each call prints one warning fewer.
- `$~` after the call is the same object with the same contents as on master.

### Tests

`test_gsub_last_match` in `test/ruby/test_string.rb` checks `$~` after `gsub` and `gsub!`: its contents and string, that the string is frozen, `nil` after no match, Hash mode, and that a MatchData already handed out is left alone. It passes on master too.

[TO RUN on this part alone: test_string, test_regexp, test_m17n, test_m17n_comb, btest, the gsub differential]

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
