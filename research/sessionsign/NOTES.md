# SessionSign: why Ruby loses, and the patch that should flip it

Lane notes, December 22, 2026. No timing loops were run: a benchmark rerun had the machine
until 15:00. Every number below is a deterministic count (instructions retired from
`/usr/bin/time -l`, Ruby object allocations from `GC.stat`) or a figure quoted from earlier
rounds. Every build and test ran under `taskpolicy -b nice -n 19`. The speed estimates are
labelled as estimates and still need the measurement agent's timing.

Starting point (throttled round, steady state): SessionSign Ruby 355 ms against Python 295 ms
per 60 runs of 500 sessions, so 1.2x. Unthrottled rounds put Ruby around 250 to 275.

## Summary

1. **Both languages run OpenSSL 3.6.5's HMAC.** CPython does not use HACL* here. Its
   `hmac.new(key, msg, hashlib.sha256)` goes to `_hashlib.hmac_new` because `hashlib.sha256` is
   `_hashlib.openssl_sha256`, which `Lib/hmac.py` routes to OpenSSL before it tries `_hmac`
   (HACL*). Ruby's `OpenSSL::HMAC.hexdigest` is in the openssl default gem 4.1.0. Both link
   `/opt/homebrew/opt/openssl@3/lib/libcrypto.3.dylib`.
2. **Ruby loses on how the openssl gem calls OpenSSL.** One `OpenSSL::HMAC.hexdigest` costs
   43,700 instructions at the Ruby level; Python's `hmac.new(...).hexdigest()` costs 24,300. SHA-256
   itself is about 2,700 of either. The gem builds an `EVP_PKEY` and an `EVP_DigestSign` context
   per call, and OpenSSL 3 runs that through its legacy-key-to-provider bridge.
3. **A gem patch cuts Ruby's HMAC to 13,800 instructions per call, below Python's 24,300.** It
   implements `OpenSSL::HMAC.digest`/`.hexdigest` in C on `HMAC()`, which every supported
   library has (OpenSSL 1.1.1, 3.x, LibreSSL, AWS-LC). That answers the maintainer's objection
   to the earlier `EVP_MAC` proposal (ruby/openssl#1133). It partly reverts ruby/openssl#371
   (2020), which moved these methods off `HMAC()` when OpenSSL 3.0 deprecated the rest of the
   HMAC API; `HMAC()` itself was never deprecated (section 3). The whole workload goes from 55.7M
   to 27.1M instructions per run; Python's is 53.1M. The workload source doesn't change.
   **Estimate, not measured: Ruby about 175 to 200 ms against Python's 295 in the throttled
   round, a 1.5x to 1.7x Ruby lead.** It is a proposed patch until ruby/openssl merges it.
   **Python already has the same one-shot, `hmac.digest(key, msg, "sha256")`, and with it
   retires 45.3M instructions per run.** Against that counterpart the estimated Ruby lead is
   about 1.25x to 1.45x (instruction-count estimate, section 2).
4. **Outside HMAC, Ruby already does less work than Python, except for Base64.** Ruby's
   `JSON.generate` + `JSON.parse` cost 10,000 instructions per session against Python's 40,600.
   Ruby loses on urlsafe Base64 (13,400 against 9,200 per session), string interpolation
   (1,400 against 200) and `split` (2,300 against 1,600).
5. **A hand-written HMAC over `Digest::SHA256` is a finding, not a fair variant.** No Ruby
   developer would write one when `OpenSSL::HMAC` is in the standard library, and Ruby removed
   its own `Digest::HMAC` in 2.2.

## 1. Facts: which HMAC each language runs

**CPython 096bd53 (`opt/python-main`).** Checked at runtime:

```
hashlib.sha256 = <built-in function openssl_sha256> _hashlib
hmac.new(...)._hmac: <class '_hashlib.HMAC'>
hmac.compare_digest: _hashlib.compare_digest
OpenSSL 3.6.5 29 Sep 2026; _hmac (HACL*) is built but unused on this path
```

- `Lib/hmac.py`, `HMAC.__init`: if `_hashopenssl` imports and `digestmod` is a str or an
  `openssl_*` constructor, it calls `_hashopenssl.hmac_new`. Only then does it try `_hmac`
  (HACL*), and only for a str digestmod. The pure-Python fallback (`_init_old`) is last.
- `Modules/_hashopenssl.c`, `hashlib_HMAC_CTX_new_from_digestmod`: digest name from a cached
  `EVP_MD` (module state `hashtable`, fetched once); `EVP_MAC_CTX_new(state->evp_hmac)` with an
  `EVP_MAC` fetched once at module init; `EVP_MAC_init(ctx, key, {digest=name})`. `hexdigest()`
  does `EVP_MAC_CTX_dup` + `EVP_MAC_final` + free, so the object stays usable. `hmac.digest()`
  (one-shot) is `EVP_Q_mac`, releasing the GIL.
- `hmac.compare_digest` is `_hashlib.compare_digest`, a constant-time compare in C. It does no
  OpenSSL work.

**Ruby 8b26712bad (`opt/ruby-master-fresh`, same in `-pgo`).** openssl gem 4.1.0, identical to
ruby/openssl master be6d828 for `ossl_hmac.c` (same blob `daead02`).

- `lib/openssl/hmac.rb`: `HMAC.hexdigest(digest, key, data)` is `new(key, digest) << data;
  hexdigest`.
- `ossl_hmac.c`, `#initialize`: `ossl_evp_md_fetch` (`EVP_get_digestbyname`, no fetch for a
  standard name), `EVP_PKEY_new_raw_private_key(EVP_PKEY_HMAC, ...)`, `EVP_MD_CTX_new`,
  `EVP_DigestSignInit`, plus `rb_ivar_set(self, "EVP_MD_holder")` on a T_DATA object.
  `#hexdigest`: `EVP_DigestSignFinal`, which on OpenSSL 3 duplicates the `EVP_PKEY_CTX` (and the
  `EVP_MAC_CTX` inside it) before finalizing.
- `OpenSSL.fixed_length_secure_compare` is already `StringValue` x2 + `CRYPTO_memcmp`: 640
  instructions per call including the workload's `bytesize` check, against Python's 480. Nothing
  to gain there.
- `Digest::SHA256` in this build calls Apple CommonCrypto (`CC_SHA256_*`; `digest/sha2.bundle`
  links only libSystem). On Linux it compiles Ruby's bundled `sha2.c`. Neither links OpenSSL.

## 2. Where the instructions go

### The OpenSSL call sequences, in C

`cprobe/hmac_paths.c`, against the same libcrypto 3.6.5, one HMAC-SHA256 of a 144-byte message
(the workload's average signed length) with the workload's 50-byte key. Instructions per call
over 200,000 calls (`counts-cprobe.txt`):

| sequence | what uses it | instructions |
|---|---|---:|
| `EVP_PKEY_new_raw_private_key` + `EVP_DigestSignInit` + update + `EVP_DigestSignFinal` | `OpenSSL::HMAC.hexdigest` today | 38,413 |
| `EVP_MD_CTX_copy` of a keyed DigestSign ctx + update + final | `hmac.dup.update(d).hexdigest`, Rails main | 17,330 |
| `EVP_MAC_CTX_new` (cached `EVP_MAC`) + `EVP_MAC_init` + update + `EVP_MAC_CTX_dup` + final | CPython `hmac.new(...).hexdigest()` | 15,901 |
| `HMAC()` (`EVP_Q_mac` on 3.x) | the gem patch; CPython `hmac.digest()` | 11,660 |
| `EVP_MAC_CTX_dup` of a keyed template + update + final | an OpenSSL-3-only keyed template | 7,623 |
| two pre-keyed `EVP_MD_CTX` (ipad, opad) copied per call, RFC 2104 on digests | no one; shows the hashing floor | 2,675 |

SHA-256 work is about 2,700 instructions. Everything above that is OpenSSL 3 provider overhead:
fetches by name, parameter parsing, allocations, `OPENSSL_cleanse`. Today's gem path pays it
three times over.

### Each step of the workload, both languages

`steps.rb` and `steps.py` run one step at a time over the 500 sessions with every input
prepared beforehand. Instructions per operation, net of each language's empty-loop cost (Ruby
PGO+LTO build with YJIT, Python main without JIT; `counts-steps.txt`, 100,000 operations each,
lowest of 3 processes). Counts carry a few hundred instructions of noise.

| step (per session) | Ruby | Python | note |
|---|---:|---:|---|
| `JSON.generate` / `json.dumps(..., separators=)` + `.encode()` | 3,200 | 21,600 | Python builds a `JSONEncoder` per call when `separators` is passed |
| Base64 urlsafe encode, no padding | 6,300 | 3,300 | Ruby: `pack("m0")` 3,500 + `tr!` 3,100 |
| sign, x2 | 2 x 43,700 | 2 x 24,300 | the loss |
| sign with the gem patch, x2 | 2 x 13,800 | | |
| `"#{data}--#{sig}"` / f-string | 1,400 | 200 | |
| `split("--", 2)` / `split("--", 1)` | 2,300 | 1,600 | `partition` costs the same as `split` in Ruby |
| length check + `fixed_length_secure_compare` / `compare_digest` | 640 | 480 | |
| Base64 urlsafe decode | 7,100 | 5,900 | Ruby: `ljust` + `tr!` 4,900, `unpack1("m0")` 3,300 |
| `JSON.parse` / `json.loads` | 6,300 | 19,100 | |
| `mix` | ~100 | 1,500 | |
| **sum per session** | **114,700** | **102,200** | |
| **sum per session, gem patch** | **55,000** | | |

The sums agree with whole-workload counts (`count.sh`, 60 runs minus setup, lowest of 3):

| config | instructions per run (500 sessions) |
|---|---:|
| Python main, no JIT (`python-3.16a`) | 53.1M |
| Ruby PGO+LTO, YJIT, stock openssl gem | 55.7M |
| same, openssl gem master built here (control) | 55.9M |
| same, gem patch | **27.1M** |
| Ruby PGO+LTO, ZJIT, stock gem / gem patch | 57.5M / **27.5M** |
| Python main, no JIT, `research/python_counterparts/session_sign_hmac_copy.py` (keyed `copy()`) | 48.3M |
| same, stock gem, `variants/session_sign_digest_hmac.rb` (HMAC over `Digest::SHA256`) | 28.8M |
| same, stock gem, `web/ruby/variants/session_sign_hmac_template.rb` (keyed `dup`) | 34.6M |
| Python, `variants/session_sign_sha2_hmac.py` (HMAC over `_sha2`) | 46.4M |
| Python main, no JIT / JIT, `research/python_counterparts/session_sign_hmac_digest.py` (`hmac.digest`, `EVP_Q_mac`) | **45.2M to 45.4M / 46.3M to 46.6M** |

The patched one-shot does fewer instructions than both Ruby workarounds the project tried
before, with the workload's own code.

**Noise band, December 22 evening** (`count_band.sh`: min to max of 3 processes, each
`(I(60) - I(0)) / 60`; `counts-band.txt`, `counts-band-ruby.txt`; the patched bundle is the
rebuilt 2c22ed8):

| config | instructions per run |
|---|---:|
| Ruby PGO+LTO, YJIT, stock gem | 55.56M to 55.69M |
| same, gem patch | 26.54M to 26.89M |
| Python main, no JIT, stock | 52.77M to 52.96M |
| Python main, JIT, stock | 54.14M to 54.36M |
| Python main, no JIT, `hmac.digest` counterpart | 45.24M to 45.37M |
| Python main, JIT, `hmac.digest` counterpart | 46.27M to 46.62M |

Per call at the Ruby level (`steps.rb`, 100,000 calls, net of the empty loop, min to max of 3):
stock `OpenSSL::HMAC.hexdigest` 42,500 to 42,900, patched 13,400 to 13,500, keyed
`hmac.dup.update(d).hexdigest` 21,000 to 21,300. The earlier session's lowest-of-3 figures
(43,700, 13,800, 21,300; 55.7M, 27.1M, 53.1M) sit at the top of these bands or up to 3%
above them, with the same binaries, so treat every count here as good to about 3%.

Ruby object allocations per run (`alloc.rb`, `GC.stat`): 10,000 stock, 8,000 with the patch
(20 to 16 per session: each one-shot no longer allocates the `OpenSSL::HMAC` and its ivar
storage).

### Why Ruby takes 1.2x the time with 1.05x the instructions

Stock Ruby retires 55.7M instructions per run where Python retires 53.1M, yet takes 355 ms
against 295, so Ruby's instructions run slower on average in this workload. HMAC is 76% of
Ruby's instructions against 47% of Python's, and most of it is OpenSSL provider overhead
(allocation, `free`, `OPENSSL_cleanse`, name lookups). We did not measure instructions per cycle
by component, so which part runs slow is an inference. The earlier ZJIT `sample` profile put
`ossl_hmac_initialize` + `ossl_hmac_hexdigest` at 64% of Ruby's time (research/jit.md).

### Estimated effect of the gem patch (estimate, not measured)

Two ways to project the throttled-round 355 ms:

- Proportional to instructions (assumes the removed instructions ran at Ruby's average rate):
  355 x 27.1 / 55.7 = **173 ms**.
- From the profile: HMAC is 64% of the time and the patch removes 68% of HMAC's instructions:
  355 x (0.36 + 0.64 x 0.32) = **200 ms**.

Against Python's 295 ms, that is Ruby ahead by 1.5x to 1.7x. Timing has to confirm it.

**Against Python's own one-shot (estimate, not measured).** `hmac.digest(key, msg, "sha256")`
has been in Python since 3.7 and goes to `EVP_Q_mac`, the same function `HMAC()` calls on
OpenSSL 3. Per call it costs 17,100 instructions against `hmac.new(...).hexdigest()`'s 24,300
(`counts-steps.txt`, `py hmac_digest_oneshot`). The whole counterpart run is 45.2M to 45.4M
instructions without the JIT (46.3M to 46.6M with it, so the JIT does not help here). Scaling
Python's 295 ms by 45.3M / 53.0M gives about 250 ms. Against Ruby's 173 to 200 ms that is a
**Ruby lead of about 1.25x to 1.45x**, and 1.7x by instruction count (45.3M against 26.5M to
27.1M). The cProfile share in the README (HMAC 15% of Python's time) would put Python's one-shot
run nearer 280 ms and the lead at 1.4x to 1.6x, but cProfile charges its own overhead to
Python-level calls, so the proportional figure is the safer one. Python's JIT has no timed
SessionSign figure in this round, so it has no projection here.

## 3. The gem patch

- Branch `hmac-oneshot` in `research/sessionsign/openssl-gem` (a clone of ruby/openssl master
  be6d828), commit 2c22ed8 (it replaces 1e2a630; see "Review fixes" below). Patch file
  `patches/0001-hmac-compute-HMAC.digest-and-HMAC.hexdigest-with-HMA.patch`. PR text in `PR.md`.
- What it changes: `OpenSSL::HMAC.digest` and `.hexdigest` move from `lib/openssl/hmac.rb` to C
  (`ossl_hmac_oneshot` in `ossl_hmac.c`), on `HMAC()`. Arguments are coerced in the old order
  (key, digest, data), so the exceptions are the same. `base64digest` is built on `digest` and
  gets the gain unchanged. The instance API (`new`, `update`, `dup`, `reset`) is untouched.
- What it does not do, and why:
  - **No `EVP_MAC` or cached `EVP_MAC`/`EVP_MD` fetches.** The maintainer turned that down in
    ruby/openssl#1133 (an issue; rhenium's comment of October 29, 2026) because LibreSSL and
    AWS-LC lack `EVP_MAC`, and suggested copying a keyed instance instead, which rails/rails#59430
    then did. `HMAC()` already does the fetches inside `EVP_Q_mac`; caching them needs `EVP_MAC`.
    A keyed `EVP_MAC_CTX` template (7,600 in C) is the next step for OpenSSL 3 only, and belongs
    with the `OpenSSL::MAC` work in ruby/openssl#891.
  - **No digest-level HMAC.** Two pre-keyed `EVP_MD_CTX` would cost 2,700 and work on every
    library, but it composes HMAC outside OpenSSL's HMAC implementation, which a FIPS provider
    would not count as its approved HMAC, and it skips the provider's key checks. It could be
    discussed upstream; not proposed here.
  - **No change to `fixed_length_secure_compare`.** It is already cheap.
  - **No GVL release.** A 12,000-instruction call is too short for it.
- Equivalence: `fuzz_oneshot.rb` compares the one-shot against `HMAC.new(key, md).update(data)`
  on random cases (19 digest spellings including an OID and `OpenSSL::Digest` instances, keys 0
  to 400 bytes, data 0 to 2,000 bytes, `to_str` arguments, a `data#to_str` that modifies the key)
  plus 7 error cases: 11,400 cases on OpenSSL 3.6.5 and 4.1.1, 10,200 on LibreSSL 4.2.1, which
  has neither BLAKE2b512 nor BLAKE2s256. Identical results everywhere. The error classes match
  master on each library (case 6, SHAKE128, is `HMACError` on OpenSSL and `DigestError` on
  LibreSSL, for master and the patch alike).

### Prior art: the patch partly reverts ruby/openssl#371

ruby/openssl#371 (rhenium, merged June 30, 2020, commit 0317e2f, part of #369 "Support OpenSSL
3.0") moved `HMAC.digest`/`.hexdigest` out of C and off `HMAC()` into `lib/openssl/hmac.rb`,
because "use of the HMAC API has been discouraged and is being marked as deprecated starting from
OpenSSL 3.0.0". The case for going back:

- OpenSSL 3.0 deprecated everything in `<openssl/hmac.h>` except `HMAC()`. In the Homebrew
  headers, `/opt/homebrew/opt/openssl@3/include/openssl/hmac.h` (3.6.5): `HMAC_size`,
  `HMAC_CTX_new/reset/free` at lines 32 to 35 and `HMAC_Init_ex`, `HMAC_Update`, `HMAC_Final`,
  `HMAC_CTX_copy/set_flags/get_md` at lines 43 to 51 are `OSSL_DEPRECATEDIN_3_0` inside
  `#ifndef OPENSSL_NO_DEPRECATED_3_0` blocks (31 to 36, 42 to 52); `HMAC_Init` (line 38) is
  `OSSL_DEPRECATEDIN_1_1_0`. Line 54, after those blocks, is
  `unsigned char *HMAC(const EVP_MD *evp_md, const void *key, int key_len,` with no marker.
  `openssl@4` (4.1.1) is the same with one line more: blocks 31 to 36 and 42 to 53, `HMAC()` at
  line 55. HMAC(3) HISTORY, in the 3.2.0 source's `doc/man3/HMAC.pod`: "All functions except for
  HMAC() were deprecated in OpenSSL 3.0." (The reviewer's "only `HMAC_CTX_*` and `HMAC_Init*`"
  undercounts: `HMAC_Update`, `HMAC_Final` and `HMAC_size` went too. The conclusion holds.)
- The C code #371 removed called `HMAC(..., NULL, &buf_len)`, so OpenSSL wrote into its static
  `static_md` buffer, and it did not check for `NULL`. The patch passes a stack buffer of
  `EVP_MAX_MD_SIZE` and raises `HMACError` on failure.
- CPython's `hmac.digest()` calls `EVP_Q_mac` on OpenSSL 3 and `HMAC()` on 1.1.1
  (`src/cpython/Modules/_hashopenssl.c`, `_hashlib_hmac_singleshot_impl`, lines 1905 and 1923).

### Review fixes (2c22ed8)

- **A `data#to_str` that modified the key changed the result.** 1e2a630 did `StringValue(key)`,
  fetched the digest, then `StringValue(data)`, and read the key bytes last. `HMAC.new` reads the
  key before `#update` converts data. Now, when data is not a String, the key is snapshotted with
  `rb_str_new_frozen` before `StringValue(data)`; a String argument costs nothing extra. (A
  `digest#to_str` that modifies the key affects master and the patch the same way, since
  `#initialize` also fetches the digest before reading the key.) New assertions in
  `test_singleton_methods` fail on 1e2a630, pass on 2c22ed8 and on master; `fuzz_oneshot.rb`
  checks the same case. The pre-2020 C code removed in #371 had the same ordering.
- **Subclass and prepend overrides of `#initialize`/`#update` no longer affect `.digest` and
  `.hexdigest`**, as before 2020. Kept as C singleton methods, with their RDoc in `ossl_hmac.c`
  as before #371. Ruby methods in `hmac.rb` calling a private C helper would keep the docs in
  place but bypass the overrides just the same, and add a Ruby call per HMAC. Stated in PR.md.
- **The ENGINE caveat is dropped from PR.md.** It said `HMAC()` re-fetches the digest by name
  while `HMAC.new` would not. On OpenSSL 3 both resolve the digest by name in the default library
  context. No OpenSSL 3.6.5 source is on this machine (Homebrew ships the bottle, and `deps/` has
  only LibreSSL); this reads the 3.2.0 source in
  `~/Projects/client-side-scopes/build/wasm32-unknown-wasip1/openssl-3.2.0`. In
  `crypto/evp/m_sigver.c`, `do_sigver_init` with the gem's explicit `EVP_MD` takes
  `mdname = EVP_MD_get0_name(type)` (lines 211 to 214) and hands the name to the provider's
  `digest_sign_init` (lines 268 to 269); for an HMAC key that is `mac_digest_sign_init` in
  `providers/implementations/signature/mac_legacy_sig.c` (line 96), which sets the digest on its
  `EVP_MAC_CTX` by that name. The `EVP_MD_fetch` the reviewer pointed to (lines 231 to 245) is
  the branch for no explicit digest, which the gem doesn't take; the effect is the same.
  `HMAC()` is `EVP_Q_mac(NULL, "HMAC", NULL, EVP_MD_get0_name(evp_md), ...)`
  (`crypto/hmac/hmac.c` line 231). The one remaining difference is narrow: an ENGINE that supplies
  the HMAC key type is picked up by `EVP_PKEY_new_raw_private_key` (the old path,
  `crypto/evp/p_lib.c` `new_raw_key_int`, lines 396 to 411), which then runs the legacy
  path, and never by `HMAC()`. OpenSSL 4 has no
  ENGINE (`HMAC_Init_ex`'s `ENGINE *impl /* must be NULL */`). Not worth a line in the PR.
- **LibreSSL fuzz count corrected** to 10,200 (BLAKE2b512 and BLAKE2s256 skipped).
- **Noise bands** for the instruction counts are in section 2.

### Tests run

| build | library | result |
|---|---|---|
| `build/patched` (2c22ed8) | OpenSSL 3.6.5 | full suite: 743 tests, 6,647 assertions, 0 failures, 0 errors, 3 skips (`logs-tests-patched-ossl3.txt`) |
| `build/patched-ossl4` (2c22ed8) | OpenSSL 4.1.1 | `test_hmac.rb` + `test_digest.rb`: 25 tests, 142 assertions, 0 failures, 0 skips; `fuzz_oneshot.rb` 11,400 cases ok (`logs-tests-patched-ossl4-libressl-hmac.txt`) |
| `build/patched-libressl` (2c22ed8) | LibreSSL 4.2.1 (built from source in `deps/`, linked statically) | `test_hmac.rb` + `test_digest.rb`: 24 tests, 134 assertions, 0 failures, 1 skip; `fuzz_oneshot.rb` 10,200 cases ok (same log) |
| `build/patched-ossl4` (1e2a630) | OpenSSL 4.1.1 | full suite: 743 tests, 6,658 assertions, 0 failures, 0 errors, 2 skips |
| `build/patched-libressl` (1e2a630) | LibreSSL 4.2.1 | full suite: 723 tests, 6,078 assertions, 0 failures, 0 errors, 47 skips |
| `build/base` (master) | OpenSSL 3.6.5 | `test_hmac.rb` with the new assertions: 9 tests, 50 assertions, 0 failures |

The full suites on 4.1.1 and LibreSSL were not rerun on 2c22ed8; the change since 1e2a630 is
inside `ossl_hmac_oneshot`, which `test_hmac.rb` and `fuzz_oneshot.rb` cover. Not run locally:
OpenSSL 1.1.1, 3.0.x, AWS-LC. (The `openssl@3.3` Homebrew keg's dylib has the `openssl@3`
install name, so a build against it loads 3.6.5. It is not a 3.3 test; `build/patched-ossl3.3`
was not rebuilt.) Run the suite with `research/sessionsign/run_gem_tests.sh <build>`.

## 4. Ruby without OpenSSL HMAC, and what Rails gets

**CPython here uses OpenSSL, so a non-OpenSSL Ruby HMAC isn't needed for symmetry.** HACL*
`_hmac` would only run on a CPython built without OpenSSL, or with a str digestmod when
`_hashlib` fails to import.

**What Ruby's standard library offers without OpenSSL: `Digest::SHA256` and nothing for HMAC.**
`Digest::HMAC` was deprecated in 1.9.2 and removed in 2.2 ("Use OpenSSL::HMAC or an external gem
instead", NEWS-2.2.0). `variants/session_sign_digest_hmac.rb` writes HMAC out from RFC 2104 over
`Digest::SHA256` (the construction in `concurrency/sign_probe.rb`); counterpart
`variants/session_sign_sha2_hmac.py` does the same over `_sha2` (HACL*). Both give checksum
3114018251. Earlier rounds timed this pair at 523 against 301 passes a second (README). A Ruby
developer would not write it: hand-rolled HMAC fails a security review when `OpenSSL::HMAC`
ships with Ruby, and no Rails or Rack code does it. It shows the floor, not a fair result. For
Ruby to ship a HACL*-style HMAC it would need a new C implementation in the digest gem; nothing
like it is proposed upstream.

**Rails.**

- Every released Rails through 8.1.4.1 calls the one-shots the patch speeds up:
  `ActiveSupport::MessageVerifier#generate_digest` is `OpenSSL::HMAC.hexdigest(@digest, @secret,
  data)` (signed and encrypted cookies, `signed_id`, Active Storage URLs, `MessageVerifier` in
  apps), and `ActionController::RequestForgeryProtection#csrf_token_hmac` is
  `OpenSSL::HMAC.digest(OpenSSL::Digest::SHA256.new, ...)`. They get 43,700 to 13,800
  instructions per HMAC with no Rails change. A signed cookie read verifies once; a read, write,
  read request signs or verifies three times.
- Rails main (unreleased) switched both to copying a keyed `OpenSSL::HMAC`
  (rails/rails#59430 for MessageVerifier, merged October 30, 2026; rails/rails#59197 for CSRF),
  which costs 21,300 per call at the Ruby level. With the gem patch the plain one-shot would be
  cheaper (13,800), would let `MessageVerifier` stay `Marshal`-able and Ractor-shareable (the
  trade-offs #59430 lists), and would need no lazy keying. If the gem patch merges, proposing
  that Rails return to the one-shot is the follow-up.

## 5. The rest of the workload

Step by step against Python (table above):

- **JSON:** Ruby's `json` extension is the cheaper side by 4x in instructions. Python's
  `json.dumps(obj, separators=(",", ":"))` constructs a `JSONEncoder` in Python on every call;
  that is how Django's signing and itsdangerous call it too, so it stays.
- **Base64 is Ruby's largest non-HMAC loss: 13,400 against 9,200 instructions per session**,
  24% of the patched Ruby run. Encode is `pack("m0")` (3,500) then `tr!("+/", "-_")` (3,100); decode is
  `ljust` + `tr!` (4,900) then `unpack1("m0")` (3,300). Python's `binascii` plus `bytes.translate`
  with a prebuilt table are cheaper on both sides. `String#tr!` rebuilds its translation table
  on every call. Candidates, not prepared: a urlsafe flag on the `m` pack directive, or a
  cached table in `tr`. Prior PRs only trimmed padding handling (ruby/ruby#4802, #1676, both
  closed). No open issue covers it.
- **String interpolation and split:** 1,200 and 700 instructions more than Python per session.
  Small.
- **No Marshal; compare is already cheap.**

## For the measurement agent

Checksum 3114018251 verified for every config below (`CHECK`-style 2-iteration runs, and the
`which_openssl.rb` helper confirms the patched bundle is the one loaded).

Gem patch, workload unchanged (proposed patch, fair once merged):

```
opt/ruby-master-pgo/bin/ruby --yjit \
  -I research/sessionsign/openssl-gem/lib -I research/sessionsign/build/patched \
  web/ruby/harness.rb SessionSign 12 60
```

Suggested `run_candidates.py` entries (paths from `ROOT`):

```python
OSSLFIX = ["-I", os.path.join(ROOT, "research", "sessionsign", "openssl-gem", "lib"),
           "-I", os.path.join(ROOT, "research", "sessionsign", "build", "patched")]
OSSLBASE = ["-I", os.path.join(ROOT, "research", "sessionsign", "openssl-gem-master", "lib"),
            "-I", os.path.join(ROOT, "research", "sessionsign", "build", "base")]
"osslfix-pgo-yjit":  ruby([PGO, "--yjit"] + OSSLFIX),
"osslfix-pgo-zjit":  ruby([PGO, "--zjit"] + OSSLFIX),
"osslfix-fresh-yjit": ruby([FRESH, "--yjit"] + OSSLFIX),
"osslbase-pgo-yjit": ruby([PGO, "--yjit"] + OSSLBASE),   # control: same compiler, master gem
"digesthmac-pgo-yjit": ruby([PGO, "--yjit", "-r", os.path.join(ROOT, "research", "sessionsign", "variants", "session_sign_digest_hmac.rb")], benches={"SessionSign"}),
"py-sha2-hmac": python([PY], jit=False, script={"web": os.path.join(ROOT, "research", "sessionsign", "variants", "session_sign_sha2_hmac.py")}, benches={"SessionSign"}),
```

The `-I` flags are safe on every web workload: `workloads.rb` requires openssl for all of them,
and only SessionSign calls it. The bundle was built against 8b26712bad headers; use it with
`ruby-master-fresh`, `-pgo` or `-lto` (it also loads in `ruby-master` 3732ab9a9f, but that is
a different ABI snapshot). Python stays as published (`python-3.16a`, `python-3.16a-jit`).
Time Python's own one-shot next to the gem patch: `py-hmac-digest` and `py-hmac-digest-jit` are
already in `run_candidates.py`. That pair is the fair comparison for the patched gem, and the
1.25x to 1.45x above is only an instruction-count estimate of it.

Also worth timing after 15:00: `concurrency/sign_probe.rb ractors full 1/6/10` with the same
`-I` flags, to see whether the one-shot changes the thread scaling limit. `HMAC()` still fetches
`EVP_MAC` and the digest by name per call, as CPython does, so it may not.

## Files

- `NOTES.md` (this file), `PR.md` (upstream PR draft)
- `openssl-gem/` (ruby/openssl clone, branch `hmac-oneshot`), `openssl-gem-master/` (worktree of master)
- `build/{base,patched,patched-ossl4,patched-libressl,base-libressl}/openssl.bundle`
- `patches/0001-...patch`
- `run_gem_tests.sh`, `fuzz_oneshot.rb`, `count.sh`, `count_band.sh` (min/max of 3), `steps.rb`, `steps.py`, `pieces.rb`, `alloc.rb`, `which_openssl.rb`
- `cprobe/hmac_paths.c` (and binary)
- `variants/session_sign_digest_hmac.rb`, `variants/session_sign_sha2_hmac.py`
- `counts-*.txt` (`counts-band.txt` Python, `counts-band-ruby.txt` Ruby: the December 22 evening bands),
  `logs-tests-patched-ossl3.txt` (2c22ed8, full suite), `logs-tests-patched-ossl4-libressl-hmac.txt`
  (2c22ed8, HMAC/digest tests and fuzz), `logs-tests-patched-ossl4.final.txt` and
  `logs-tests-patched-libressl.txt` (1e2a630, full suites)
- `deps/libressl` (LibreSSL 4.2.1 from cdn.openbsd.org, SHA256 verified, static build for testing)
