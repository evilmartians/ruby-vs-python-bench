# PR draft for ruby/openssl (local only, not opened)

Branch: `hmac-oneshot` in `research/sessionsign/openssl-gem` (commit e7bc380, on top of master be6d828). It replaces 2c22ed8, which raised where `HMAC.new` didn't under some FIPS providers (NOTES.md, December 22 night). 2c22ed8 in turn replaced 1e2a630, which read the key after `data#to_str`.
Patch file: `patches/openssl-gem/1-hmac-oneshot.patch` (the same patch is in `research/sessionsign/patches/0001-hmac-compute-HMAC.digest-and-HMAC.hexdigest-with-HMA.patch`).

Before opening: fill in the wall-clock table after the timing run, and check whether the base64digest line in the body still holds. The full suites were rerun on e7bc380 on all three libraries and in FIPS mode (NOTES.md).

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

The C code removed in #371 also passed `md = NULL`, so `HMAC()` wrote into its static buffer, and it did not check for failure. This version writes into a buffer on the stack. If `HMAC()` fails, it runs the `HMAC.new` code path instead, so the class methods accept what they accepted before and raise the same `OpenSSL::HMACError`. On success that path is never touched.

#1133 proposed moving HMAC to `EVP_MAC`, and you pointed out that LibreSSL and AWS-LC don't have it, so that would mean two implementations. `HMAC()` exists in every library this gem supports: OpenSSL 1.1.1, OpenSSL 3.x, LibreSSL and AWS-LC. There is no `#ifdef`. You also suggested copying a keyed instance there, which Rails main now does; the numbers below put this one-shot below that copy.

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
- The exceptions are the same: `OpenSSL::Digest::DigestError` for an unknown digest, `TypeError` for a key or data that isn't a String, checked in the same order as before (key, digest, data). A digest that HMAC can't use, such as SHAKE128, raises `OpenSSL::HMACError` with the same message as before ("EVP_DigestSignInit: ..."), because a failed `HMAC()` falls back to the old path.
- The key bytes are the ones read before data is converted, as with `HMAC.new(key, digest) << data`, so a `data#to_str` that modifies the key string doesn't change the result. When data is a String, nothing is copied.
- A subclass or a prepended module that overrides `#initialize` or `#update` no longer affects `.digest` and `.hexdigest`, as before #371. I kept them as C singleton methods with their RDoc in `ossl_hmac.c`, where it was before #371. Ruby methods in `hmac.rb` calling a private C helper would keep the docs where they are now, but would skip those overrides all the same, and add a method call to every HMAC.
- FIPS: on OpenSSL 3, `HMAC()` is `EVP_Q_mac()`, and the two paths reach different HMAC implementations in the FIPS provider. `EVP_Q_mac()` fetches the public `HMAC`, which applies the 112-bit minimum key length when the provider is configured with `hmac-key-check`. The `EVP_PKEY` path gets the module's internal `HMAC` (`internal = 1` in `hmac_prov.c`), which skips that check. OpenSSL added the check to the `EVP_PKEY` path in 3.5.9, 3.6.5, 4.0.3 and 4.1.0 (`mac_legacy_sig.c`, `hmac_check_key`). So with a FIPS provider from 3.4.0 up to 3.5.8, 3.6.4 or 4.0.2 and `-hmac_key_check`, `HMAC()` rejects a 13-byte key that `HMAC.new` accepts. I tested this with OpenSSL 3.6.5 built with `enable-fips`, loading either its own FIPS provider or the 3.6.4 one, each installed with and without `-hmac_key_check`. Without the fallback, the class methods raised for keys of 0 to 13 bytes under the 3.6.4 provider with the key check, where `HMAC.new` returned a result. With the fallback, `HMAC.new` and the class methods agree in all four configurations. `test_singleton_methods_accept_what_new_accepts` covers this. It fails without the fallback under that configuration and passes everywhere else. The CI FIPS job installs the provider without `-hmac_key_check`, so it wouldn't catch the difference.
- Providers and properties: the gem has no API for a property query or a library context. Both paths fetch the MAC and the digest by name in the default library context with no property query, so default properties such as `fips=yes`, `OpenSSL.fips_mode=` and providers loaded with `OpenSSL::Provider.load` affect both the same way. An `OpenSSL::Digest` passed in only contributes its name: `HMAC()` passes `EVP_MD_get0_name(md)` to `EVP_Q_mac()`, and `EVP_DigestSignInit()` passes the same name to the provider's `digest_sign_init`. I checked this under the FIPS configurations above, with and without loading the default provider and turning `fips_mode` off.
- The zero-length key case from #538 is covered by `test_zero_length_key` and passes.
- `HMAC.base64digest` is built on `HMAC.digest`, so it gets the same speedup without changes.

### Tests

On macOS arm64 the full test suite passes against OpenSSL 3.6.5 (744 tests, 0 failures), OpenSSL 4.1.1 (744 tests, 0 failures) and LibreSSL 4.2.1 (724 tests, 0 failures, 47 skips). It also passes in FIPS mode, run the way the CI's `test_fips` step runs it, against OpenSSL 3.6.5 built with `enable-fips` (732 tests, 0 failures, 72 skips), both with its own FIPS provider and with the 3.6.4 provider installed with `-hmac_key_check`. I added assertions to `test_singleton_methods` for an `OpenSSL::Digest` argument, empty data, agreement with the incremental interface, a `data#to_str` that modifies the key, and the exceptions above; they pass before and after the change. I also added `test_singleton_methods_accept_what_new_accepts` for the FIPS case above. I haven't run OpenSSL 1.1.1, 3.0.x or AWS-LC locally; the CI matrix covers them.

### Why it matters

Every widely used gem I checked that computes an HMAC calls these class methods, often with a key that changes from call to call, where a keyed instance can't be reused. In current releases:

- Rails 8.1.4.1: `MessageVerifier#generate_digest` (`hexdigest`; signed cookies, signed ids, Active Storage URLs), `csrf_token_hmac` (`digest`), Active Record deterministic encryption's IV (`digest`), and the Mailgun and Mandrill ingresses in Action Mailbox. Rails main has moved `MessageVerifier` (except when frozen) and CSRF to copying a keyed `OpenSSL::HMAC` (rails/rails#59430, rails/rails#59197); with this PR the one-shot would cost less than that copy.
- jwt 3.5.0 (HS256/384/512 signing and verification), aws-sigv4 1.12.1 (four `digest` calls and one `hexdigest` per signed request, each with a new key), rack-session 2.1.2 (encrypted cookies), devise 5.0.4 (reset, confirmation and unlock tokens), rotp 6.4.0 (TOTP/HOTP), stripe 22.0.0, twilio-ruby 7.14.1, slack-ruby-client 3.4.0, shopify_api 16.5.0 and shopify_app 23.0.6 (webhook signatures), oauth 1.1.9, simple_oauth 1.0.4 and signet 0.22.6 (OAuth 1.0 signing), omniauth-facebook 11.0.0 and googleauth 1.18.0.

Those get the speedup with no change.
