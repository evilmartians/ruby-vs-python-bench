# PR draft (not opened): String#gsub: less work per match with a String replacement

Branch: `textproc-gsub-str-mode` in `src/ruby-textproc` (base: master 8b26712bad). Revision 2,
after an adversarial review refuted revision 1's "behavior is unchanged" (revision 1 is kept as
branches `textproc-gsub-str-mode-v1` / `-v1-bench` and as `out/v1/*.diff`).
Patch files: `research/textproc/patches-gsub-core.diff` (C), `research/textproc/patches-gsub-tests.diff` (tests),
`research/textproc/patches-gsub-bench.diff` (benchmark cases).

## Title

String#gsub: skip per-match MatchData strings, the closing re-search and template temporaries

## Body

`String#gsub(regexp, string)` runs no Ruby code between its searches, but it still pays for
several things only Ruby code could observe:

1. **A frozen copy of the receiver per match when the replacement has a backreference.** The
   `need_backref_str` logic from [Bug #9676] drops the copy only when the replacement has no
   backslash. With `'<b>\1</b>'` every search calls `rb_str_new4(str)`, which allocates and,
   for an embedded receiver (most short strings), copies its bytes. The template is expanded by
   `rb_reg_regsub_match(repl, str, match)`, which reads the registers and `str` directly and
   never the MatchData's string, so the copy is unused until the MatchData becomes `$~`.
2. **A second search of the last match.** After the loop, `rb_pat_search0(pat, str, last, 1,
   &match)` runs the regexp again from the start of the last match, only to give `$~` its
   string. In STR mode (and FAST_MAP mode while no Ruby code has run) `match` was reused by
   every search and the failed final search does not touch it, so it still holds the last
   match. For a one-match line this was a third search per `gsub` call.
3. **`$~` set and cleared on every search.** `rb_backref_set` per search walks to the frame's
   svar.
4. **A String per match for template expansion.** `do_regsub` builds a new String for each
   match, which is then appended to the result.
5. **Code range scans of pieces whose code range is known.** Pieces copied from a 7-bit
   receiver, and literal pieces of a 7-bit template, were appended with
   `ENC_CODERANGE_UNKNOWN` and scanned again.

What the patch does, in STR mode with a Regexp pattern:

- **The searches go into a MatchData private to the call.** A new `rb_reg_search_quiet`
  neither reads nor writes `$~`. The first successful search allocates a MatchData, later
  searches reuse it, and it has no string, so it stays hidden from `ObjectSpace` (as incomplete
  MatchData already are since [Bug #19159]). At the end `rb_match_set_backref_str` gives it a
  frozen copy of the receiver, reveals it and sets `$~`, once, instead of searching again
  (item 2). After no match `$~` is set to `nil`, as before.
- In FAST_MAP mode (Hash replacement, no default proc, `String#eql?` not redefined) the
  searches still set `$~` each time, as on master; only the closing re-search is replaced by
  completing the last MatchData.
- A template with backreferences is expanded straight into the result buffer (`do_regsub` takes
  an optional destination), when both encodings are ASCII-compatible and the template's
  encoding is the receiver's or the template is 7-bit; otherwise the old path runs.
- Pieces copied from a 7-bit receiver, and literal pieces of a 7-bit template, are appended as
  7-bit. Only the 7-bit case is forwarded, which is always true for a piece of a 7-bit string;
  everything else is still scanned.
- An empty replacement is not appended.

Block mode, and Hash mode with a default proc or non-String values, keep the old code, including
the closing re-search, since Ruby code runs inside them.

### What changes for `$~`

On normal return, `$~` holds what it held on master: the last match, with a frozen copy of the
receiver as its string, or `nil` after no match. A MatchData that was already handed out (busy)
is never written to, as before. Three things differ:

- **When a search raises, `$~` keeps the value it had before the call.** A search raises on
  `Regexp::TimeoutError`, or when an interrupt delivered at Onigmo's interrupt check (every 128
  steps, `CHECK_INTERRUPT_IN_MATCH_AT`) raises: `Thread#raise`, `Interrupt` from a signal
  handler, `Timeout.timeout`. Such an exception is raised after the match returns (fcb2a3926c,
  described in #20126). On master every successful search sets `$~`, so after the raise `$~` is
  the last match found before it, or unchanged if the first search raised. With the patch it is
  always the value from before the call. Both are complete, consistent MatchData; the private
  MatchData of the interrupted call is dropped without ever having been visible.
- **The MatchData in `$~` after a call is a new object.** Master reuses the MatchData already in
  `$~` when it is not busy; the patch allocates one per call that matches. Only `ObjectSpace` can
  tell, since reading `$~` from Ruby marks it busy.
- **One fewer "historical binary regexp match" warning per call.** That warning is printed once
  per search (a `/.../n` regexp against a non-7-bit, non-binary string), and the closing
  re-search is gone. Results and `$~` are otherwise identical in all 18,670 cases of a
  differential against master (`research/textproc/gsub_diff.rb`: 17 receivers in UTF-8, EUC-JP,
  UTF-16LE, binary, US-ASCII and broken UTF-8, 18 patterns, 19 templates, through `gsub`,
  `gsub!`, `sub`, Hash and block forms, printing the result bytes, encoding, code range and every
  field of `$~` afterwards).

Revision 1 of this patch took the MatchData from `$~` when it was not busy and wrote the
registers of each new match into it while leaving its string pointing at the old string,
relying on the closing step to fix the string. An exception skips that step, which left `$~`
with offsets into the receiver and the string of the previous match (`$~[0]` then read out of
bounds); the same half-written object was visible mid-call to `ObjectSpace.each_object` from
another thread, and through `$~` to another thread running a lambda that shares the frame's
svar ([Bug #17507]). The three new tests below fail on revision 1 and pass on master and on
this revision.

### Deterministic estimates

Instructions retired (macOS `proc_pid_rusage`), master 8b26712bad `-O3` vs the patch, same
flags. Not timings; the machine was in use for other measurements.

`benchmark/string_gsub.yml` (new cases added by this PR; per iteration):

| case | master | patch | change |
|---|---:|---:|---:|
| template_backref_short_lines (100 lines, `'<strong>\1</strong>'`) | 1,292,487 | 818,307 | -37% |
| template_two_backrefs_short_lines (`'<a href="\2">\1</a>'`) | 1,694,445 | 916,753 | -46% |
| static_replacement_short_lines | 921,997 | 584,411 | -37% |
| strip_tags (one 11 KB string, `""`) | 940,206 | 783,690 | -17% |
| escape (Hash replacement) | 4,517,540 | 4,391,291 | -3% |
| escape_utf8 (Hash, non-ASCII) | 4,310,689 | 4,304,621 | 0% |
| gsub_no_match_shared | 46,650 | 46,414 | (noise) |

The private MatchData costs one allocation per call that matches, about 100 instructions:
revision 1, which reused `$~`, measured 807,922 / 912,232 / 579,027 / 778,504 on the first four
rows.

A Markdown-subset renderer (150 posts, three `gsub` calls per line plus a tag strip) went from
109.2 M to 85.0 M instructions per run under YJIT (-22%), and from 110.6 M to 86.5 M in the
interpreter. Built with PGO+ThinLTO (same profile and flags for both): 87.2 M to 69.1 M under
YJIT. A query-string parser built on `URI.decode_www_form` (which calls `gsub!` with a Hash) went
from about 54 M to 51 M, and a router built on `Regexp#match` (no gsub) was unchanged (both
measured on revision 1).

### Tests

New in `test/ruby/test_string.rb`:

- `test_gsub_last_match`: `$~` contents, string, frozenness, `nil` after no match, Hash mode,
  `gsub!`, a busy MatchData left alone.
- `test_gsub_template_pieces`: `\0`, `` \` ``, `\'`, `\\`, `\k<name>`, non-ASCII receiver and
  template, binary, US-ASCII template, an incompatible template raising
  `Encoding::CompatibilityError`, empty replacement keeping the 7-bit range.
- `test_gsub_last_match_after_timeout`: a `Regexp::TimeoutError` raised after three matches
  leaves `$~` whole (its string and every group's offsets agree), for a template, a static
  replacement and an empty one.
- `test_gsub_incomplete_match_not_visible`: while a search runs, another thread walking
  `ObjectSpace.each_object(MatchData)` never sees a MatchData of this regexp with another string.
- `test_gsub_incomplete_match_not_shared_through_lambda`: the [Bug #17507] shape, a lambda
  called from threads started in another method; every `$~` the reader thread sees is whole.

The two thread tests `omit` themselves if no thread switch happened during the 0.5 s search.
The first two pass on master too; the last three fail on revision 1 and pass on master.

`make test-all TESTS="ruby/test_string.rb ruby/test_regexp.rb ruby/test_m17n.rb
ruby/test_m17n_comb.rb"`: 1,013 tests, 596,505 assertions, 0 failures, 0 errors, 1 skip (also
present in the revision 1 run). `make btest`: PASS all 2,162 tests. ruby/spec `core/string`,
`core/matchdata`, `core/regexp`, `language/predefined`, `language/regexp`: 220 files, 5,026
examples, 13,511 expectations, 0 failures.

### Related work

- #20126 (merged November 2026) locks the target string during a match and documents that
  interrupts, and with them other threads, trap handlers and finalizers, run in the middle of a
  match. That is why a MatchData must not sit half-written in `$~` across a `gsub` search.
- #15754 (open) gives `gsub` with a String pattern and same-length replacement its own path,
  which also sets the last-match data itself at the end. It touches the same lines of
  `str_gsub` and has to answer the same question about `$~` on the exception path.
- [#16987] (draft) forwards the receiver's code range for copied pieces in more cases than the
  7-bit one here, and conflicts textually with the code range part. Either can land first.
- [Bug #9676] (the `need_backref` flag), [Misc #20652] and #12801 (MatchData reuse in gsub),
  #20632 (locking the string during blocks).

### The internal helper `rb_str_buf_cat_enc_cr`

`do_regsub` lives in re.c and appends template pieces with a known code range, but the function
that takes one, `rb_enc_cr_str_buf_cat`, is static in string.c. The patch adds a one-line
wrapper declared in `internal/string.h`, outside `RUBY_SYMBOL_EXPORT_BEGIN`, so it has hidden
visibility and is not part of the C API, like `rb_str_new_owned` next to it. Forwarding the
code range there is worth about 1.4 M instructions per run of the Markdown renderer (-O3, YJIT: 84.0 M with it, 85.4 M
without, 1.6%); without it the helper and the two `*_cr` variables in
`do_regsub` go. If reviewers prefer, the static function itself can be made non-static instead
of adding a name.

### How it could be split

1. **Closing re-search elimination.** On master, in STR and FAST_MAP mode, `match` already
   holds the last match with its string (the first search, or every search, copies it), so
   `rb_pat_search0(pat, str, last, 1, &match)` can become `rb_backref_set(match)`. Small, no
   new API, no `$~` change except the warning count.
2. **Quiet search into a private MatchData.** `rb_reg_search_quiet`,
   `rb_match_set_backref_str`, `need_backref_str = 0` in STR mode. This carries the
   exception-path change above, so it should carry the three new tests.
3. **Direct template append.** The `dest` parameter of `do_regsub` and
   `rb_reg_regsub_match_append`. Independent of 2.
4. **Code range forwarding.** The 7-bit pieces in `str_gsub` (overlaps #16987) and in
   `do_regsub` (needs the helper above).
5. **Empty-replacement skip.** One line; could ride with 4.

[Bug #9676]: https://bugs.ruby-lang.org/issues/9676
[Bug #17507]: https://bugs.ruby-lang.org/issues/17507
[Bug #19159]: https://bugs.ruby-lang.org/issues/19159
[Misc #20652]: https://bugs.ruby-lang.org/issues/20652
[#16987]: https://github.com/ruby/ruby/pull/16987
