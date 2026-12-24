# TextProcessing: why Ruby loses and what flips it

Lane: TextProcessing (web/ruby/workloads.rb #7, web/python/workloads.py #7). December 22, 2026.
No timing loops were run (another agent was timing the machine). Every number here is
**instructions retired**, read in-process with macOS `proc_pid_rusage` (`insn.rb`, `insn.py`)
or per process with `/usr/bin/time -l` (`icount.sh`). Counts repeat within about 1%.
Instructions are an estimate of speed, not a measurement of it: IPC differs between the two
interpreters and between builds. All builds and tests ran under `taskpolicy -b nice -n 19`.

## Summary

1. **The gap is per-match machinery in `String#gsub`, plus whitespace `split`.** Per full run
   (150 posts), PGO+LTO Ruby with YJIT retires 85.3 M instructions and Python main 66.9 M
   (1.27x; the timing ratio was about 1.2x). The three inline `gsub` calls are 9.3 M of the
   18.4 M gap, the tag strip 5.3 M, `split.size` 5.9 M, `slugify` 2.3 M; `html_escape` gives
   back 3.0 M (Ruby's is in C, Python's is five `str.replace` calls).
2. **The regex search itself is not slower.** `match?` over all lines costs 3.1 M against
   Python's `search` at 3.9 M. Onigmo and sre use the same idea for these patterns (literal
   prefix scan, then match), see "What sre does" below.
3. **`String#gsub` with a String replacement did three avoidable things per match:** it gave
   every MatchData a frozen copy of the receiver when the replacement had a backreference
   (`'<strong>\1</strong>'` does), set `$~` on every search, and built a temporary String per
   match for the template. And once per call it **searched the last match again** just to give
   `$~` its string. Pieces copied from the 7-bit receiver were also scanned for their code
   range again.
4. **Proposed patch `textproc-gsub-str-mode` removes all of that.** `$~` after a normal
   return is what master leaves; when a search raises mid-call, `$~` keeps its value from
   before the call (master leaves the last match found before the raise). This is revision 2:
   an adversarial review refuted revision 1's "behavior is unchanged", see "Review and
   revision 2" below. The numbers in this point are revision 1's; revision 2's are in that
   section and differ by about 1%. Same build flags (-O3, YJIT): 106.5 M to 83.0 M instructions per run
   (-22%); interpreter 111.1 M to 86.6 M. The three inline `gsub` calls drop from 49.6 M to
   30.1 M, below Python's 30.6 M for the same three `re.sub` calls.
   **With PGO+LTO** (`opt/ruby-master-textproc-gsub-pgo`, same profile and flags as
   `opt/ruby-master-pgo`): 88.5 M to 70.2 M under `--yjit`, and 68.7 M with
   `all_fair.rb`, against Python main's 66.4 M (tail-call build 67.6 M). The instruction
   ratio goes from 1.33 to 1.03. Before the patch the time ratio (about 1.2) was a bit below
   the instruction ratio (1.31), so this estimate puts Ruby at rough parity with Python on
   TextProcessing: within a few percent either way. Only a timed run can say which side of
   parity; this is the build to time.
5. **Open upstream PRs cover two more pieces:** #21008 (opened December 21) makes `downcase`
   take the ASCII path when the code range is unknown, which is the 8x `slug downcase` gap
   (titles come from interpolation, whose code range is unknown); #21007 adds a `memchr` path
   to Onigmo's single-byte `slow_search`. #16987 (draft) overlaps part 5 of our patch.
6. **What is left after the patch (PGO+LTO, `--yjit`):** Ruby is now ahead on the Markdown
   step (30.5 M against 39.3 M) and behind on whitespace `split` (about 600 instructions per word
   against Python's 350: allocation and per-piece bookkeeping, not GC; 14.6 M against 8.6 M),
   the tag strip (18.0 M against 15.1 M: the per-search fixed cost in `onig_search`, about
   1,350 instructions per match on a dense tag strip against sre's 960), `slugify` (4.4 M
   against 2.75 M, of which #21008 and `text_processing_strip.rb` remove about 1.3 M) and
   `split("\n")`.
7. **No idiomatic code change flips it.** The only fair variant with an effect is the existing
   `text_processing_strip.rb` (0.5%). `gsub!` for the second and third substitutions, the block
   form, `tr_s`, `downcase(:ascii)` and a `match?` guard were no better or not equivalent.

## Method note: why there is no sampling profile

A macOS `sample` of the workload under `taskpolicy -b` (`out/sample-fresh-yjit.txt`) put 19% in
`rb_iseq_mark_and_move` and 7% in `rb_builtin_fixnum_inc`, with hundreds of samples on single
addresses. `sample` records wall-clock stacks, and a throttled background thread that is not
running is recorded at the PC where it was preempted, so those piles are waits, not work.
`GC.stat` puts marking at 0.1 ms per run. Instruction counts per stage do not have this problem,
so this lane uses them instead. The instrumented build (`opt/ruby-master-pgo-gen`) gave exact
call counts per run.

## How the time divides (stage by stage)

`tp_insn.rb` / `tp_insn.py`: each stage over the inputs it sees in one run (all 150 posts),
instructions, millions. Ruby -O3 is `opt/ruby-master-fresh` (8b26712bad), PGO+LTO is
`opt/ruby-master-pgo`, Python is `opt/python-main` (CPython main 096bd53, PGO+LTO, no JIT).
Files: `out/stages-*.txt`.

| Stage | Ruby -O3 YJIT | Ruby -O3 YJIT + patch | Ruby PGO+LTO YJIT | Python main | PGO/Python |
|---|---:|---:|---:|---:|---:|
| `html_escape` / `html.escape` | 1.01 | 0.95 | 0.93 | 3.93 | 0.24 |
| `split("\n")` | 3.54 | 4.32 | 2.74 | 1.81 | 1.51 |
| line dispatch (`start_with?`, slice) | 2.18 | 2.19 | 1.98 | 1.80 | 1.10 |
| `gsub` bold `'<strong>\1</strong>'` | 15.28 | 9.60 | 12.19 | 10.43 | 1.17 |
| `gsub` code `'<code>\1</code>'` | 15.27 | 9.71 | 12.28 | 9.66 | 1.27 |
| `gsub` link `'<a href="\2">\1</a>'` | 20.11 | 12.02 | 16.77 | 11.08 | 1.51 |
| inline total | 49.60 | 30.14 | 39.87 | 30.60 | 1.30 |
| markdown total | 56.86 | 38.04 | 45.60 | 39.29 | 1.16 |
| `downcase` / `lower` | 0.88 | 0.88 | 0.73 | 0.09 | 7.8 |
| slug `gsub` | 4.18 | 3.40 | 3.57 | 2.62 | 1.36 |
| slug trim (`gsub(/\A-+\|-+\z/)` / `strip`) | 0.95 | 0.88 | 0.78 | 0.09 | 8.4 |
| `body.split.size` / `len(body.split())` | 19.35 | 19.31 | 14.57 | 8.62 | 1.69 |
| tag strip `gsub(/<[^>]+>/, "")` | 25.76 | 21.53 | 20.97 | 15.11 | 1.39 |
| whole `run` | 106.50 | 82.97 | 85.34 | 66.93 | 1.27 |

PGO+LTO with the patch, `--yjit` (`out/stages-ruby-gsubpatch-pgo-yjit.txt`), against the
PGO+LTO column above and Python: inline total 24.69 M (39.87, Python 30.60); markdown 30.47 M
(45.60, 39.29); tag strip 18.00 M (20.97, 15.11); slug `gsub` 2.99 M (3.57, 2.62); word split
14.63 M (14.57, 8.62); whole run 67.48 M (85.34, 66.93).

(The `split("\n")` row moves between runs because GC work lands in whichever stage triggers
it; GC is 1.4% of a run's instructions with YJIT, measured by disabling it.)

Mapping of steps: `ERB::Util.html_escape` = `html.escape`; `split("\n")` = `split("\n")`;
`start_with?` + `line[3..]` = `startswith` + `line[3:]`; `gsub(re, template)` = `re.sub(template)`;
`downcase` = `lower`; slug trim = `strip("-")` (regex in workloads.rb, `delete_prefix/suffix` in
`text_processing_strip.rb`); `split.size` = `len(split())`; `gsub(TAG, "")` = `TAG.sub("")`.

## Inside one `gsub` stage

`gsub_parts.rb` / `gsub_parts.py` on the bold stage (1,800 lines, 1,104 with a match) and the
tag strip (150 documents, 10,224 matches). Millions of instructions. Files `out/gsub-parts-*`.

| | Ruby PGO+LTO YJIT | Ruby -O3 YJIT | Ruby -O3 YJIT + patch | Python |
|---|---:|---:|---:|---:|
| search only (`match?` / `search`) | 3.12 | 3.57 | 3.55 | 3.86 |
| `gsub` static replacement | 10.53 | 13.11 | 8.70 | 6.91 (`sub`) |
| `gsub` template `\1` | 12.32 | 15.09 | 9.42 | 10.74 |
| `gsub` block / Python callable | 12.09 | 15.21 | 14.95 | 10.04 |
| `sub` (one replacement) | 8.12 | 9.74 | 9.46 | 10.54 (`count=1`) |
| `gsub` on the 696 lines without a match | 1.00 | 1.15 | 1.23 | 2.16 |
| `gsub` on the 1,104 lines with a match | 11.20 | 14.03 | 8.12 | 8.58 |
| tag strip `gsub(TAG, "")` | 20.72 | 25.72 | 21.44 | 15.14 |

Reading it: a miss is cheaper in Ruby than in Python, even though Ruby must return a new
String where Python returns the same object. On a hit, master's `gsub` cost about 10,100
instructions per line against Python's 7,800, and `gsub` cost 4.2 M more than `sub` on the same
lines although the only extra work is one failing search per line. That 4.2 M was the closing
re-search plus the per-search `$~` and string copies.

Call counts per run from the instrumented build `opt/ruby-master-pgo-gen` (unpatched; `llvm-profdata`
entry counts of a 10-run profile minus a 0-run profile, `out/prof/percall-fresh.txt`):
24,012 `onig_search` calls per run, 18,162 of them successful; about 3,600 of the successful
ones are the closing re-search. 32,224 `coderange_scan` calls. 79,716 `rb_current_ec`
(a thread-local lookup through `_tlv_get_addr` on macOS) and 27,640 `rb_vm_svar_lep`
(`$~` access).

## The patch: `textproc-gsub-str-mode`

Source copy `src/ruby-textproc` (from `src/ruby-fresh`, master 8b26712bad), branch
`textproc-gsub-str-mode`, two commits. Build `opt/ruby-master-textproc-gsub` (same configure
line as `opt/ruby-master-fresh`, -O3). Patch files: `patches-gsub-core.diff`,
`patches-gsub-tests.diff`, `patches-gsub-bench.diff`. PR text: `PR-gsub.md`.

In `str_gsub` (string.c), when the replacement is a String and the pattern a Regexp
(no Ruby code can run between searches):

- search with `need_backref_str = 0` and a new `rb_reg_search_quiet` that neither reads nor
  sets `$~`: the first successful search allocates a MatchData private to the call, later ones
  reuse it, and it stays hidden from ObjectSpace (it has no string); set `$~` at the end, or
  `nil` when nothing matched (revision 1 took the MatchData from `$~`; see below);
- at the end, complete that MatchData (frozen copy of the receiver, reveal, set `$~`)
  instead of running the regexp again from the start of the last match (also in FAST_MAP mode,
  where no Ruby code ran either and every search already set `$~`);
- expand a template with backreferences straight into the result buffer (`do_regsub` in re.c
  takes an optional destination) when both encodings are ASCII-compatible and the template
  is 7-bit or in the receiver's encoding; otherwise the old path runs;
- pass the 7-bit code range of the receiver and of the template to the pieces copied from
  them (only the 7-bit case, which is always true for a piece of a 7-bit string);
- skip appending an empty replacement.

Block mode and Hash mode with a default proc or non-String values keep the old code, including
the closing re-search, because Ruby code inside them can read `$~`.

Correctness (revision 1; revision 2's results are in "Review and revision 2" below):
- Checksums: TextProcessing 123286811 in interpreter, `--yjit` and `--zjit`.
- `make test-all TESTS="ruby/test_string.rb ruby/test_regexp.rb ruby/test_m17n.rb
  ruby/test_m17n_comb.rb"`: 1,007 tests, 596,431 assertions, 0 failures, 0 errors, 1 skip
  (`out/test-all-gsub.log`).
- `make btest`: PASS all 2,162 tests (`out/btest-gsub.log`).
- Two new tests (`test_gsub_last_match`, `test_gsub_template_pieces`) pin down `$~` after
  `gsub` (contents, frozen string, `nil` after no match, Hash mode, `gsub!`, a busy MatchData
  left alone) and template expansion across encodings. They pass on unpatched master too.

Effect, instructions per run (`icount.sh`, 30 runs; revision 1, measured earlier in the day):

| Mode | master -O3 | patch -O3 | master PGO+LTO | patch PGO+LTO | Python main |
|---|---:|---:|---:|---:|---:|
| interpreter | 111.1 M | 86.6 M | 89.3 M | 71.9 M | 66.4 M |
| `--yjit` | 108.4 M | 86.6 M | 88.5 M | 70.2 M | |
| `--zjit` | 109.8 M | 87.6 M | 88.0 M | 70.2 M | |
| `--yjit` + `all_fair.rb` | | | 87.4 M | 68.7 M | |

The PGO+LTO patched build (`opt/ruby-master-textproc-gsub-pgo`, built by `build_pgo.sh` from a
clean copy `src/ruby-textproc-pgo/src` with `patches-gsub-core.diff` applied) uses the existing
profile `src/ruby-variants/pgo.profdata`; the functions the patch changed lost their profile
(hash mismatch), so a profile retrained on the patched source could do slightly better. All
eight web checksums match in interpreter, `--yjit` and `--zjit` on it (24 of 24).

`benchmark/string_gsub.yml` (new cases in the branch; `out/bench-yml-insn.txt`):
template with one backreference -37%, with two -46%, static replacement on short lines -37%,
tag strip on an 11 KB string -17%; the existing Hash-replacement cases are within 2%.

Upstream status: no existing issue or PR covers the per-match string copy for templates, the
closing re-search or the template temporaries. Related history: [Bug #9676] introduced the
`need_backref` flag (copy only when the template has a backslash); [Misc #20652] and
ruby/ruby#12801 brought back MatchData reuse in STR and FAST_MAP mode; ruby/ruby#16987
(draft, May 2026) forwards the receiver's code range for copied pieces, which overlaps one
bullet here and conflicts textually with it.

Other workloads with the patch (`wl_insn.rb`, after 20 warm-up runs, two counts of 20 runs each,
`--yjit`, -O3 builds): RequestParse 53.9 / 55.4 M to 51.3 / 51.2 M (its `URI.decode_www_form`
uses `gsub!` with a Hash), HtmlRender 3.01 M to 2.94 / 2.84 M, JsonApi 11.2 M to 9.85 M, Router
unchanged (43.8 / 43.5 M against 44.5 / 44.0 M). All eight web checksums match in interpreter,
`--yjit` and `--zjit`. (A first try with `icount.sh` and only 10 runs counted YJIT compilation
inside the window and showed JsonApi doubling; the warmed-up counts above replace it.)

### Review and revision 2

An adversarial review refuted revision 1's "behavior is unchanged". Revision 1's
`rb_reg_search_quiet` took the MatchData in `$~` when it was not busy, wrote each new match's
registers into it and left its string pointing at the old string, relying on the closing step
to fix the string. An exception skips that step: `Regexp::TimeoutError`, or an interrupt that
raises at Onigmo's interrupt check (`Thread#raise`, `Interrupt`, `Timeout`). Repro (the same
code is in `test_gsub_last_match_after_timeout`):
`"zz" =~ /(z)(q)?(z)?/`, then `("aaa" + "x" * 40 + "!").gsub(Regexp.new('(a)|(x+x+)+y\2',
timeout: 0.05), '<\1>')`, which matches `a` three times and then backtracks until the timeout
(the backreference turns off Onigmo's match cache, so it does backtrack). On revision 1, `$~`
afterwards has string `"zz"`, offsets of the third `a` and `$~[0] == "\u0000"`. Master leaves the
last `a` match, complete. The half-written object was also visible mid-call to
`ObjectSpace.each_object(MatchData)` from another thread, and through `$~` to another thread
running a lambda that shares the frame's svar (Bug #17507).

**Fix (revision 2, branch `textproc-gsub-str-mode`, now commits e13224a and c7c01bf):** in quiet
mode the MatchData never comes from `$~`. The first successful search allocates one, later
searches reuse it, it stays hidden from ObjectSpace while it has no string, and `$~` is written
once, at the end. If a search raises, `$~` keeps its value from before the call. Revision 1 is
kept as branches `textproc-gsub-str-mode-v1` and `-v1-bench`, its patch files in `out/v1/`.

Tests (`out/v2/`):
- Three new tests in `test_string.rb`: `test_gsub_last_match_after_timeout` (the repro above,
  for a template, a static replacement and `""`: `$~`'s string and every group's offsets must
  agree), `test_gsub_incomplete_match_not_visible` (a thread walks
  `ObjectSpace.each_object(MatchData)` during a 0.5 s search) and
  `test_gsub_incomplete_match_not_shared_through_lambda` (the Bug #17507 shape: a lambda called
  from threads started in another method; the reader's `$~` must match its own regexp). The
  thread tests `omit` if no thread switch happened. Standalone copy: `out/v2/test_gsubfix.rb`
  (`ruby -I src/ruby-textproc/tool/lib out/v2/test_gsubfix.rb`). Run three times each: all three
  fail on revision 1 (`opt/ruby-master-textproc-gsub` as installed before the rebuild), all pass
  on master (`opt/ruby-master-fresh`) and on revision 2 (in tree, and both new installs).
  The lambda test needed a reader MatchData with room for the searcher's registers
  (`match_alloc_or_reuse` only reuses one with enough capacity), hence `/(b)(q)?(z)?/`.
- `make test-all TESTS="ruby/test_string.rb ruby/test_regexp.rb ruby/test_m17n.rb
  ruby/test_m17n_comb.rb"`: 1,013 tests, 596,505 assertions, 0 failures, 0 errors, 1 skip.
- `make btest`: PASS all 2,162 tests.
- ruby/spec (`make test-spec`, the in-tree checkout) `core/string`, `core/matchdata`,
  `core/regexp`, `language/predefined_spec.rb`, `language/regexp_spec.rb`, `language/regexp`:
  220 files, 5,026 examples, 13,511 expectations, 0 failures.
- Differential `gsub_diff.rb` (no differential script from the review was found under
  `research/`, so this one is new): 18,670 `gsub`/`gsub!`/`sub`/Hash/block cases over 17
  receivers (UTF-8, EUC-JP, UTF-16LE, binary, US-ASCII, broken UTF-8), 18 patterns and 19
  templates, printing result bytes, encoding, code range and every field of `$~`. Revision 2
  against `opt/ruby-master-fresh`: identical except that master prints 104 more "historical
  binary regexp match /.../n" warnings, one per `gsub` call from the closing re-search.
  Revision 1 differs only in the three timeout lines (`consistent=false`).
- All 8 web checksums in interpreter, `--yjit` and `--zjit`: 24 of 24 on both new installs
  (`out/v2/check8-*.txt`).

Builds, both from the clean copy `src/ruby-textproc-pgo/src` (8b26712bad, `git apply` of the new
`patches-gsub-core.diff`; `git diff 8b26712` there equals it):
- `opt/ruby-master-textproc-gsub`: `build_o3.sh ruby-textproc-pgo ruby-master-textproc-gsub`
  (out of tree in `build-o3`, the configure line of `opt/ruby-master-fresh`). Revision 1's -O3
  install had been built in tree in `src/ruby-textproc`, same configure line.
- `opt/ruby-master-textproc-gsub-pgo`: `build_pgo.sh ruby-textproc-pgo ruby-master-textproc-gsub-pgo`,
  same flags and the same profile `src/ruby-variants/pgo.profdata` as `opt/ruby-master-pgo`,
  so the training test list is the one in `src/ruby-variants/train.sh` by construction. The
  changed functions still have no profile.

Instructions per run (`icount.sh`, 30 runs, all measured again in the evening;
`out/v2/icount-*.txt`):

| Mode | master -O3 | rev 2 -O3 | master PGO+LTO | rev 1 PGO+LTO | rev 2 PGO+LTO | Python main |
|---|---:|---:|---:|---:|---:|---:|
| interpreter | 110.6 M | 86.5 M | | | 71.2 M | 67.2 M |
| `--yjit` | 109.2 M | 85.0 M | 87.2 M | 69.8 M | 69.1 M | |
| `--zjit` | | 85.7 M | | | 69.8 M | |
| `--yjit` + `all_fair.rb` | | | 87.3 M | 68.8 M | 68.8 M | |

Python main is the median of five counts (66.2 to 67.5 M). **TextProcessing ratio, rev 2
PGO+LTO YJIT against Python main: 69.1 / 67.2 = 1.03, and 68.8 / 67.2 = 1.02 with
`all_fair.rb`** (master PGO+LTO: 1.30). Revision 2 costs nothing measurable against revision 1
here (counts move by about 1% between repeats). The private MatchData is one allocation per
`gsub` call that matches, about 100 instructions: in `benchmark/string_gsub.yml` the template
case is 818,307 against revision 1's 807,922 per 100 lines (master 1,292,487;
`out/v2/bench-yml-insn.txt`). Stages are unchanged from revision 1
(`out/v2/stages-ruby-gsubpatch-*.txt`).

`rb_str_buf_cat_enc_cr` stays: it is the only way for `do_regsub` in re.c to reach the static
`rb_enc_cr_str_buf_cat`, it is declared outside `RUBY_SYMBOL_EXPORT_BEGIN` (hidden visibility,
not C API), and forwarding the code range through it saves 1.4 M instructions per run (-O3
YJIT in tree: 84.0 M with, 85.4 M with `str_cr`/`src_cr` forced to unknown).

### Combined with the two open upstream PRs (`textproc-combo`)

Branch `textproc-combo` in `src/ruby-textproc` = revision 1 of the patch + ruby/ruby#21007 +
ruby/ruby#21008 applied as fetched (`upstream-prs/`). It was not rebased onto revision 2; its
in-tree build was replaced by revision 2's (the tree is now on `textproc-gsub-str-mode`).
Measured while it was built in tree (-O3, not installed). Checksums match in all three modes. Stage changes against
the patch alone (`out/stages-ruby-combo-yjit.txt`): `downcase` 0.88 M to 0.18 M (#21008; Python
0.09 M), the code `gsub` 9.71 M to 9.11 M and the tag strip 21.5 M to 21.0 M (#21007). Whole run
85.5 M under `--yjit` against 86.6 M for the patch alone: about 1% more.

## Upstream PRs that also move this workload

- ruby/ruby#21008 "Optimize String case mapping for unknown coderange and short strings"
  (open, December 21, 2026). `case_option_single_p` only takes the ASCII path when the code
  range is already known to be 7-bit; strings from interpolation never have it set, so every
  title went through the full Unicode `rb_str_casemap`. Measured here (`cr_micro.rb`): 735 K
  instructions for 150 titles with the code range unknown, 221 K with it known. #21008 computes
  it. ruby/ruby#17415 (open) fuses the copy and the mapping.
- ruby/ruby#21007 "Use memchr fast path in Onigmo slow_search" (open, December 21, 2026).
  Single-byte exact prefixes (`` ` ``, `[`, `<`) use `slow_search`; the lines are short, so the
  effect here is small.
- ruby/ruby#20786 (Naraku, a new engine, draft build option) and #20204 (Onigawara, a Rust port,
  experiment) are engine replacements; neither was built here.
- Interpolation leaves the code range unknown (`rb_str_concat_literals` starts from an empty
  buffer with an unknown range and `rb_str_buf_append` keeps it). No PR found. Small here once
  #21008 lands.

## Next C-level steps (not built)

- **A gsub scan context.** In STR mode no Ruby code runs, so the regexp could be prepared
  (`reg_prepare_re`, encoding check, variant lookup) and the receiver locked once per `gsub`
  call instead of once per search, with registers kept in one buffer and copied into the
  MatchData only at the end. `search_overhead.rb` puts Ruby's dense-match cost at about 1,350
  instructions per match after the patch against sre's 960; this would recover part of that,
  mostly in the tag strip (about 10,000 searches per run). The catch: a lock held across the
  loop has to be released on every raise (timeout, interrupt), so it needs `rb_ensure`.
- **Whitespace `split`.** About 600 instructions per word against Python's 350, with GC at 1.4%
  of a run. The per-word path is `split_string` → `rb_str_subseq` → `rb_enc_str_new` →
  `str_alloc_embed` → `newobj_of`, then `rb_ary_push`; the instrumented build counts about a
  dozen GC-side helper calls per allocation (`heap_idx_for_size`, `newobj_init`,
  `rb_shape_transition_slot_size`, `gc_validate_pc`, and so on). Not attempted here.
- **`ERB::Util.html_escape` and interpolation return strings with an unknown code range.**
  Each costs one extra scan later (small here once #21008 lands). The erb fix would be in
  `ext/erb/escape/escape.c` (a default gem); the interpolation one in `rb_str_buf_append`
  (an empty receiver could take the appended string's code range). No PR found for either.

## What sre does for these patterns

CPython compiles each pattern with an INFO block (`re._compiler._code`):
`\*\*(.+?)\*\*` has literal prefix `**` (length 2) and minimum length 5; `` `([^`]+)` ``,
`\[...` and `<[^>]+>` have one-character prefixes, and `[^a-z0-9]+` a charset. `SRE(search)`
scans for a one-character prefix with a bare `while (*ptr != c)` loop and starts the match after
the prefix (`sre_lib.h` around line 1807). Onigmo picks the same strategy: an exact-string
optimization (`slow_search` for one byte, Sunday quick search for `**`) plus a minimum-length
check, on the US-ASCII variant of the regexp when the subject is 7-bit. That is why `match?`
costs Ruby no more than `search` costs Python. Where sre is cheaper is around the search:
`pattern_subx` checks the template for a backslash once (`memchr`), keeps a literal template as
the same object, builds no match object per hit, appends slices to a list and joins once. The
patch gives Ruby the same shape. Onigmo still pays more fixed cost per `onig_search` call
(region setup, `match_at` prologue, `onigenc_get_prev_char_head`), about 400 instructions
per match more than sre on a dense tag strip (`search_overhead.rb`).

## Idiomatic variants

All keep Python's algorithm and output (checksum 123286811). Instructions per run on
`opt/ruby-master-pgo --yjit`:

| Variant | Instructions | Note |
|---|---:|---|
| workloads.rb | 87.9 M | |
| `web/ruby/variants/text_processing_strip.rb` (slug trim with `delete_prefix`/`delete_suffix`, as Python uses `strip`) | 87.4 M | fair, already in `all_fair.rb` |
| `research/textproc/variants/text_processing_bang.rb` (`gsub!` for the 2nd and 3rd substitution; Python's `re.sub` returns the same object on no match) | 88.0 M | no gain: `gsub!` is dearer on a hit than it saves on a miss |
| block form `gsub(re) { "<b>#{$1}</b>" }` | (stage: 12.09 vs 12.32 M) | Python's callable form gains the same, so not a fair gain |
| `downcase(:ascii)` | (stage: 225 K vs 735 K) | differs from `str.lower` for some non-ASCII input (Kelvin sign); not equivalent |
| `tr_s("^a-z0-9", "-")` | see research/workloads.md | no Python counterpart (flagged there) |

A Python developer would write this workload the same way (precompiled patterns, `re.sub` with
a template, `html.escape`, `len(s.split())`), so no Python-side change is called for either.

[Bug #9676]: https://bugs.ruby-lang.org/issues/9676
[Misc #20652]: https://bugs.ruby-lang.org/issues/20652

## Files

- `insn.rb`, `insn.py`: in-process instruction counters. `icount.sh`: per-run counts of a
  harness run. `tp_insn.*`: stages. `gsub_parts.*`: inside a gsub stage. `cr_micro.rb`: code
  range effects. `split_micro.rb`: whitespace split per word. `search_overhead.rb`: per-search
  fixed cost. `bench_yml_insn.rb`: instructions per benchmark-driver case. `gcstat.rb`: GC per run.
- `build_pgo.sh`: PGO+ThinLTO build of a patched clean copy with the existing profile.
  `build_o3.sh`: the -O3 build of the same copy.
- `gsub_diff.rb`: semantics/encoding differential for `gsub` and `$~`, run under two rubies.
- `intree-ruby.sh`: runs the uninstalled in-tree build of `src/ruby-textproc` (currently branch
  `textproc-gsub-str-mode`, revision 2). `wl_insn.rb`: warmed-up instructions per run of any web workload.
- `PR-gsub.md`: title and body for the upstream PR (not opened).
- `upstream-prs/`: diffs of ruby/ruby#16987, #17415, #20923, #21007, #21008 as fetched.
- `out/`: raw outputs, logs, the instrumented-build profile counts. `out/v1/`: revision 1's patch
  files. `out/v2/`: revision 2's test logs, counts, differential outputs and standalone tests.

## Part 1 alone: closing re-search removal (December 23, 2026)

Cut as `patches/ruby/4-string-gsub-template.part1.patch`: worktree `src/ruby-gsub-part1`, branch
`gsub-part1`, b3f0b61 on 8b26712bad. `string.c`: after the loop, in STR and FAST_MAP mode with a
Regexp pattern, `rb_backref_set(match)` replaces `rb_pat_search0(pat, str, last, 1, &match)`; every
other case keeps the search. Why that is enough: every search in those modes reuses `match`
(`match_alloc_or_reuse` keeps `RMATCH(match)->str`; `match_reuse` frees only the onig region and
the char-offset cache), the final failed search returns before touching it, and the first search
runs with `need_backref_str = -1`, so `match` already holds a frozen copy of the receiver even when
later searches skip it (static template). The commit also carries `test_gsub_last_match` and the
four `benchmark/string_gsub.yml` cases from `patches-gsub-bench.diff`. The real-callers YAML stays
an attachment (`patches/ruby/4-string-gsub-template.real-callers.yml`).

Build `opt/ruby-master-gsub-part1` (`-O3`, configure line of `ruby-master-fresh`). Tests
(`research/patch-bench/out/tests-gsub1.log`, `correctness-gsub1-count.txt`):

- `test_string`, `test_regexp`, `test_m17n`, `test_m17n_comb`: 1,005 tests, 0 failures, 0 errors
  in the interpreter, `--yjit`, `--zjit`. `btest` PASS 2,162 / 2,159 (YJIT) / 2,162 (ZJIT).
- `gsub_diff.rb`: 18,674 lines identical to `ruby-master-fresh` in all three modes after stripping
  the "historical binary regexp match" warnings, of which master prints 507 and part 1 403.
- `test_gsub_last_match` alone passes on stock master and on part 1 (19 assertions each).

Wall clock (`research/patch-bench/time_rest.sh`, `out/time-gsub1-{interp,yjit,zjit}.md`, 5
benchmark-driver runs, medians, load at the starts 1.5 to 4.3):

| | interp | YJIT | ZJIT |
|---|---:|---:|---:|
| `template_backref_short_lines` | 1.28x | 1.29x | 1.31x |
| `template_two_backrefs_short_lines` | 1.25x | 1.34x | 1.43x |
| `static_replacement_short_lines` | 1.47x | 1.41x | 1.41x |
| `strip_tags` | 0.99x | 0.98x | 0.99x |
| existing six cases | 0.95-1.05x | 1.00-1.03x | 0.99-1.05x |
| `Mail::Field#unfold`, folded | 1.28x | 1.23x | 1.23x |
| `Date._parse` | 1.21x | 1.19x | 1.21x |
| `Inflector#underscore` | 1.33x | 1.33x | 1.40x |
| `simple_format` | 1.07x | 1.07x | 1.08x |
| Redmine footnotes | 1.15x | 1.16x | 1.10x |
| Rack decode (Hash) | 1.18x | 1.16x | 1.15x |

Part 1 alone takes 20 to 32% off the time of the short-line cases in the interpreter (for
comparison, the instruction estimate for the whole series on them was 37 to 46% fewer
instructions). The ruby-bench `--headline` placeholder was filled on December 23 (next section).

### ruby-bench headline apps, master vs gsub part 1 (December 23, 2026)

`research/patch-bench/headline_rest.sh`, p4 rounds: hexapdf, railsbench, mail, lobsters,
liquid-render and sequel from ruby-bench ad736c2, each under its own harness (10 warm-up + 20
measured iterations, not `run_benchmarks.rb --headline`), `ruby-master-fresh` against
`ruby-master-gsub-part1`, interpreter, YJIT and ZJIT, two rounds. Outputs
`research/patch-bench/out/headline-rest/p4-*-{1,2}.txt`.

Master mean over patched mean, round 1 / round 2:

| | interp | YJIT | ZJIT |
|---|---|---|---|
| hexapdf | 1.01 / 1.00 | 1.00 / 1.00 | 0.99 / 0.99 |
| railsbench | 0.99 / 1.01 | 0.98 / 0.65 | 0.99 / 0.95 |
| mail | 0.97 / 0.99 | 1.02 / 0.99 | 1.11 / 1.23 |
| lobsters | 1.02 / 1.09 | 1.03 / 0.98 | 1.00 / 0.99 |
| liquid-render | 1.01 / 0.95 | 1.00 / 1.01 | 1.00 / 1.03 |
| sequel | 1.03 / 0.93 | 1.16 / 1.05 | 1.02 / 1.00 |

No measurable change. Round 2 ran under load (iterations up to 1.6x round 1's); its outliers go
both ways. mail and sequel iterations are 24 to 42 ms at 1 ms resolution. The patch's effect
shows on the benchmark-driver cases and real callers above, which call `gsub` with a template on
short strings. We did not profile how much of an iteration these six apps spend in such calls.
