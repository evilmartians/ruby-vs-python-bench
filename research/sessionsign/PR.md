# PR draft for ruby/openssl (local only, not opened)

Branch: `hmac-oneshot` in `research/sessionsign/openssl-gem` (commit 2c22ed8, on top of master be6d828; it replaces 1e2a630, which read the key after `data#to_str`).
Patch file: `research/sessionsign/patches/0001-hmac-compute-HMAC.digest-and-HMAC.hexdigest-with-HMA.patch`.

Before opening: fill in the wall-clock table after the timing run, check whether the base64digest line in the body still holds, and rerun the full suites on OpenSSL 4.1.1 and LibreSSL 4.2.1 (on 2c22ed8 only `test_hmac.rb`, `test_digest.rb` and `fuzz_oneshot.rb` were rerun there; the full suites ran on 1e2a630).

Local notes, not for the PR body. All of this is instruction-count estimates; nothing was timed.

- Python has had this one-shot all along: `hmac.digest(key, msg, "sha256")` is `EVP_Q_mac`, the same path `HMAC()` takes on OpenSSL 3. Its SessionSign counterpart (`research/python_counterparts/session_sign_hmac_digest.py`, checksum 3114018251) retires 45.2M to 45.4M instructions per run without the JIT and 46.3M to 46.6M with it (min to max of 3 processes, `counts-band.txt`). Ruby with this patch retires 26.5M to 26.9M.
- Projected against that counterpart, Ruby with the patch would lead by about 1.25x to 1.45x (Ruby 173 to 200 ms; Python about 250 ms, scaling its 295 ms by 45.3M / 53.0M instructions). Against stock Python the projection stays 1.5x to 1.7x. See NOTES.md, "Estimated effect".

---

## Title

hmac: compute HMAC.digest and HMAC.hexdigest with HMAC()

## Body

`OpenSSL::HMAC.digest` and `.hexdigest` create a full `OpenSSL::HMAC` instance for every call: an `EVP_PKEY` from the key, an `EVP_MD_CTX`, `EVP_DigestSignInit()`, then `EVP_DigestSignFinal()`, which on OpenSSL 3 duplicates the `EVP_PKEY_CTX` once more. For a short message nearly all of that is setup. This PR implements the two class methods in C with the one-shot `HMAC()` function and leaves the instance API alone.

### This partly reverts #371

#371 moved these two methods out of C and off `HMAC()` into `lib/openssl/hmac.rb`, because the low-level HMAC API was being deprecated in OpenSSL 3.0. In the end OpenSSL 3.0 deprecated everything in `<openssl/hmac.h>` except `HMAC()`:

- In the OpenSSL 3.6.5 and 4.1.1 headers, `HMAC_size`, `HMAC_CTX_new`, `HMAC_CTX_reset`, `HMAC_CTX_free`, `HMAC_Init_ex`, `HMAC_Update`, `HMAC_Final`, `HMAC_CTX_copy`, `HMAC_CTX_set_flags` and `HMAC_CTX_get_md` are `OSSL_DEPRECATEDIN_3_0` inside `#ifndef OPENSSL_NO_DEPRECATED_3_0` (`include/openssl/hmac.h` lines 31 to 52 in 3.6.5, 31 to 53 in 4.1.1), and `HMAC_Init` is `OSSL_DEPRECATEDIN_1_1_0`.
- `HMAC()` is declared after those blocks with no marker: line 54 in 3.6.5 and line 55 in 4.1.1, `unsigned char *HMAC(const EVP_MD *evp_md, const void *key, int key_len, ...)`. It still compiles with `OPENSSL_NO_DEPRECATED_3_0`.
- HMAC(3), HISTORY: "All functions except for HMAC() were deprecated in OpenSSL 3.0." On 3.x it is a wrapper around `EVP_Q_mac()`.

The C code removed in #371 also passed `md = NULL`, so `HMAC()` wrote into its static buffer, and it did not check for failure. This version writes into a buffer on the stack and raises `OpenSSL::HMACError` if `HMAC()` fails.

#1133 proposed moving HMAC to `EVP_MAC`, and you pointed out that LibreSSL and AWS-LC don't have it, so that would mean two implementations. `HMAC()` exists in every library this gem supports: OpenSSL 1.1.1, OpenSSL 3.x, LibreSSL and AWS-LC. There is one code path and no `#ifdef`. You also suggested copying a keyed instance there, which Rails main now does; the numbers below put this one-shot below that copy.

### Cost per call

Instructions retired per HMAC-SHA256 of a 144-byte message with a 50-byte key, OpenSSL 3.6.5, macOS arm64, from `/usr/bin/time -l`. The C rows are over 200,000 calls. The Ruby rows are over 100,000 calls, net of an empty loop, as the range across 3 processes; a run on another day came out 1% to 3% higher.

| | instructions per call |
|---|---:|
| C: `EVP_PKEY_new_raw_private_key` + `EVP_DigestSignInit` + update + final (what `HMAC.hexdigest` does today) | 38,400 |
| C: `EVP_MD_CTX_copy` of a keyed context + update + final (`hmac.dup.update(data).hexdigest`) | 17,300 |
| C: `HMAC()` (this PR) | 11,700 |
| Ruby: `OpenSSL::HMAC.hexdigest("SHA256", key, data)`, master | 42,500 to 42,900 |
| Ruby: the same call with this PR | 13,400 to 13,500 |
| Ruby: `hmac.dup.update(data).hexdigest` on a keyed instance, master | 21,000 to 21,300 |

So the one-shot class methods become about 3x cheaper by instruction count, and cheaper than copying a pre-keyed instance. Each call also allocates one Ruby object (the result) instead of three.

[Wall-clock numbers: benchmark-ips table to be filled in.]

### Compatibility

- Output is unchanged. I compared the class methods against `HMAC.new(key, md).update(data).digest` on random cases: MD5, SHA-1, SHA-2, SHA-3, SM3, BLAKE2, RIPEMD-160 and MD5-SHA1, digest given as a name, an OID and an `OpenSSL::Digest`, keys of 0 to 400 bytes, data of 0 to 2,000 bytes. They are identical on OpenSSL 3.6.5 and 4.1.1 (11,400 cases) and LibreSSL 4.2.1 (10,200 cases; LibreSSL has no BLAKE2b512 or BLAKE2s256).
- The exceptions are the same: `OpenSSL::Digest::DigestError` for an unknown digest, `TypeError` for a key or data that isn't a String, checked in the same order as before (key, digest, data). An `HMAC()` failure raises `OpenSSL::HMACError`, as before; only the message text changes.
- The key bytes are the ones read before data is converted, as with `HMAC.new(key, digest) << data`, so a `data#to_str` that modifies the key string doesn't change the result. When data is a String, nothing is copied.
- A subclass or a prepended module that overrides `#initialize` or `#update` no longer affects `.digest` and `.hexdigest`, as before #371. I kept them as C singleton methods with their RDoc in `ossl_hmac.c`, where it was before #371. Ruby methods in `hmac.rb` calling a private C helper would keep the docs where they are now, but would skip those overrides all the same, and add a method call to every HMAC.
- The zero-length key case from #538 is covered by `test_zero_length_key` and passes.
- `HMAC.base64digest` is built on `HMAC.digest`, so it gets the same speedup without changes.

### Tests

The full test suite passes against OpenSSL 3.6.5, OpenSSL 4.1.1 and LibreSSL 4.2.1 on macOS arm64. I added assertions to `test_singleton_methods` for an `OpenSSL::Digest` argument, empty data, agreement with the incremental interface, a `data#to_str` that modifies the key, and the exceptions above; they pass before and after the change. I haven't run OpenSSL 1.1.1, 3.0.x or AWS-LC locally.

### Why it matters

Rails 8.1 and earlier call these class methods for every signed message: `ActiveSupport::MessageVerifier#generate_digest` uses `OpenSSL::HMAC.hexdigest`, and `csrf_token_hmac` uses `OpenSSL::HMAC.digest`. Those apps would get the speedup with no change. Rails main has since moved both to copying a keyed `OpenSSL::HMAC` (rails/rails#59430, rails/rails#59197); with this PR the one-shot call would cost less than that copy.
