# Superseded versions

Older versions of patches and drafts, kept at their original paths under `archive/` so the research notes still make sense. Use `../patches/` for the current ones.

- `research/bignum-short-quotient.patch`: the one-line GMP threshold patch. It made some divisions about 2x slower; replaced by `patches/ruby/5-bignum-gmp-limb-copy.patch`.
- `research/jit/patches/`: first drafts of the `Array#<=>` and ZJIT patches.
- `research/reportagg/pr/array-cmp-fastpath/` and `research/upstream/array-cmp/`: `Array#<=>` versions that compared an equal prefix twice on fallback; folded into `patches/ruby/1-array-cmp-fastpath.patch`.
- `research/reportagg/pr/ruby-iterators/`: also moved `each_with_index` and `group_by` into Ruby. Under a JIT they then bypass `Enumerable` monkeypatches, and three existing tests fail. Not merge-ready; `patches/ruby/2-array-count-sum-in-ruby.patch` keeps only `count` and `sum`.
- `research/textproc/out/v1/`: `gsub` revision 1. If an exception interrupted a `gsub`, `$~` could read past the end of a string. Fixed in revision 2, `patches/ruby/4-string-gsub-template.patch`.
- `research/upstream/pidigits-gmp/experiment-knobs.patch`: a measurement build that switches division rules by environment variable.
- `research/upstream/macos-lto-configure/bug-report.md`: the first draft of the LTO bug report.
- `archive/openssl-gem/1-hmac-oneshot.pr.long.md`: the full openssl PR text (1,378 words), with every benchmark row, instruction counts, the full caller list and the FIPS details. `patches/openssl-gem/1-hmac-oneshot.pr.md` is the ~40-line version; answers to review questions can come from here.
- `patches/ruby/`: four patches set aside on December 23, 2026, to keep the upstream list to the changes that matter most. `2-array-count-in-ruby.*` (slower in the interpreter), `3-zjit-skewed-megamorphic-static-type.*` (no measurable change on our workloads), `5-bignum-gmp-limb-copy.*` (pidigits 2.38x, but outside the web story) and `7-zjit-loop-warmup.issue.md` (better as a comment on Shopify/ruby#1030). Research notes: `research/reportagg/`, `research/upstream/zjit-receiver-type/`, `research/upstream/pidigits-gmp/`, `research/upstream/jit-loop-warmup/`.
