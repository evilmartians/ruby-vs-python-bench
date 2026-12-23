# hmac: compute HMAC.digest and HMAC.hexdigest with HMAC()

The simplest HMAC API should not be the slowest one. Today `OpenSSL::HMAC.hexdigest(digest, key, data)` costs about twice as much as copying a pre-keyed instance, and most gems call the one-shot with a key that changes from call to call, so they cannot keep an instance.

Callers in current releases include:

- Rails 8.1.4.1: `MessageVerifier#generate_digest` (`hexdigest`; signed cookies, signed ids, Active Storage URLs), `csrf_token_hmac` (`digest`), Active Record deterministic encryption's IV (`digest`), and the Mailgun and Mandrill ingresses in Action Mailbox.
- jwt 3.5.0 (HS256/384/512 signing and verification) and aws-sigv4 1.12.1 (four `digest` calls and one `hexdigest` per signed request, each with a new key).
- rack-session 2.1.2 (encrypted cookies), devise 5.0.4 (reset, confirmation and unlock tokens), rotp 6.4.0 (TOTP/HOTP).
- Webhook signatures in stripe 22.0.0, twilio-ruby 7.14.1, slack-ruby-client 3.4.0, shopify_api 16.5.0 and shopify_app 23.0.6. OAuth 1.0 signing in oauth 1.1.9, simple_oauth 1.0.4 and signet 0.22.6. Also omniauth-facebook 11.0.0 and googleauth 1.18.0.

Rails main has moved `MessageVerifier` (unless frozen) and CSRF to copying a keyed `OpenSSL::HMAC` (rails/rails#59430, rails/rails#59197). With this PR the one-shot costs less than that copy on OpenSSL 3, and about the same on LibreSSL. The other gems get the speedup with no change.

### What it does

`OpenSSL::HMAC.digest` and `.hexdigest` create a full `OpenSSL::HMAC` instance for every call: an `EVP_PKEY` from the key, an `EVP_MD_CTX` and `EVP_DigestSignInit()`. On OpenSSL 3, `EVP_DigestSignFinal()` then duplicates the `EVP_PKEY_CTX` once more. For a short message nearly all of that is setup. This PR implements the two class methods in C with the one-shot `HMAC()` function. The instance API does not change.

### This partly reverts #371

#371 moved these two methods out of C and off `HMAC()`, because the low-level HMAC API was being deprecated in OpenSSL 3.0. In the end OpenSSL 3.0 deprecated everything in `<openssl/hmac.h>` except `HMAC()`:

- In the OpenSSL 3.6.5 and 4.1.1 headers, the `HMAC_CTX_*`, `HMAC_Init_ex`, `HMAC_Update`, `HMAC_Final` and `HMAC_size` declarations are `OSSL_DEPRECATEDIN_3_0`. `HMAC()` is declared after them with no marker, and it still compiles with `OPENSSL_NO_DEPRECATED_3_0`.
- HMAC(3), HISTORY: "All functions except for HMAC() were deprecated in OpenSSL 3.0." On 3.x it is a wrapper around `EVP_Q_mac()`.

The C code removed in #371 passed `md = NULL`, so `HMAC()` wrote into its static buffer, and it did not check for failure. This version writes into a buffer on the stack. If `HMAC()` fails, it runs the `HMAC.new` code path instead, so the class methods accept what they accepted before and raise the same `OpenSSL::HMACError`. On success that path is never touched.

#1133 proposed moving HMAC to `EVP_MAC`. You pointed out that LibreSSL and AWS-LC don't have it, so that would mean two implementations. `HMAC()` exists in every library this gem supports: OpenSSL 1.1.1, OpenSSL 3.x, LibreSSL and AWS-LC. There is no `#ifdef`. You also suggested copying a keyed instance. On OpenSSL 3.6 the numbers below put this one-shot below that copy.

### Cost per call

Microseconds per call, from benchmark-driver i/s, median of 5 runs. `hmac_oneshot.yml` is attached (this repository has no benchmark directory). HMAC-SHA256 of a 144-byte message with a 50-byte key, Ruby master 8b26712bad (`-O3`, interpreter), macOS arm64 (M2 Pro). The machine was shared: each run started once the 1-minute load average had stayed under 3 for a minute, and it read 1.4 to 3.6 at the starts.

| | OpenSSL 3.6.5, master | with this PR | LibreSSL 4.2.1, master | with this PR |
|---|---:|---:|---:|---:|
| `HMAC.hexdigest("SHA256", key, data)` | 3.31 | 0.98 (3.4x) | 1.74 | 1.26 (1.4x) |
| `HMAC.digest("SHA256", key, data)` | 3.09 | 0.96 (3.2x) | 1.84 | 1.23 (1.5x) |
| `HMAC.digest(OpenSSL::Digest.new("SHA256"), key, data)` | 3.04 | 0.93 (3.3x) | 1.66 | 1.15 (1.4x) |
| `HMAC.base64digest("SHA256", key, data)` | 3.27 | 1.08 (3.0x) | 1.87 | 1.36 (1.4x) |
| `hmac.dup.update(data).hexdigest`, keyed instance | 1.28 | 1.28 | 1.23 | 1.22 |
| `HMAC.new(key, "SHA256").update(data).hexdigest` | 3.07 | 3.09 | 1.73 | 1.72 |

On OpenSSL 3.6 the one-shot now costs less than copying a keyed instance. On LibreSSL, where `EVP_PKEY` setup is cheaper, it costs about the same as the copy. The instance rows are unchanged, as expected. Not measured here: OpenSSL 1.1.1 and 3.0 (not installed on this machine) and Linux.

Supplementary: instructions retired per HMAC-SHA256 of a 144-byte message with a 50-byte key, OpenSSL 3.6.5, macOS arm64, `/usr/bin/time -l`. Ruby rows are over 100,000 calls, net of an empty loop, as the range across 3 processes.

| | instructions per call |
|---|---:|
| `OpenSSL::HMAC.hexdigest("SHA256", key, data)`, master | 42,500 to 42,900 |
| the same call with this PR | 13,400 to 13,500 |
| `hmac.dup.update(data).hexdigest` on a keyed instance, master | 21,000 to 21,300 |

In C, the same work costs 38,400 instructions through `EVP_PKEY` and `EVP_DigestSignInit()`, 17,300 through `EVP_MD_CTX_copy()` of a keyed context, and 11,700 through `HMAC()`. Each call also allocates one Ruby object (the result) instead of three.

### Behaviour changes

- Output does not change. I compared the class methods with `HMAC.new(key, md).update(data).digest` on random cases: MD5, SHA-1, SHA-2, SHA-3, SM3, BLAKE2, RIPEMD-160 and MD5-SHA1, the digest given as a name, an OID and an `OpenSSL::Digest`, keys of 0 to 400 bytes and data of 0 to 2,000 bytes. They are identical on OpenSSL 3.6.5 and 4.1.1 (11,400 cases) and LibreSSL 4.2.1 (10,200 cases; LibreSSL has no BLAKE2).
- Exceptions do not change: `OpenSSL::Digest::DigestError` for an unknown digest and `TypeError` for a key or data that isn't a String, checked in the same order as before (key, digest, data). A digest that HMAC can't use, such as SHAKE128, raises `OpenSSL::HMACError` with the same message as before, because a failed `HMAC()` falls back to the old path.
- The key bytes are read before data is converted, as with `HMAC.new(key, digest) << data`. So a `data#to_str` that modifies the key string does not change the result.
- A subclass or a prepended module that overrides `#initialize` or `#update` no longer affects `.digest` and `.hexdigest`. This was also true before #371. The methods are C singleton methods again, with their RDoc in `ossl_hmac.c`.
- `HMAC.base64digest` is built on `HMAC.digest`, so it gets the same speedup.

### FIPS

On OpenSSL 3, `HMAC()` is `EVP_Q_mac()`, and the two paths reach different HMAC implementations in the FIPS provider. `EVP_Q_mac()` fetches the public `HMAC`, which applies the 112-bit minimum key length when the provider is installed with `-hmac_key_check`. The `EVP_PKEY` path gets the module's internal `HMAC`, which skips that check. OpenSSL added the check to the `EVP_PKEY` path in 3.5.9, 3.6.5, 4.0.3 and 4.1.0. So with a FIPS provider from 3.4.0 up to 3.5.8, 3.6.4 or 4.0.2 and `-hmac_key_check`, `HMAC()` alone would reject a short key that `HMAC.new` accepts, as czj noted in #1133.

The fallback covers this. When `HMAC()` fails, the class methods take the `HMAC.new` path, so the two always agree. I tested OpenSSL 3.6.5 built with `enable-fips`, loading its own FIPS provider or the 3.6.4 one, each installed with and without `-hmac_key_check`. `HMAC.new` and the class methods agree in all four configurations. `test_singleton_methods_accept_what_new_accepts` covers this case. It fails without the fallback under the 3.6.4 provider with the key check. The CI FIPS job installs the provider without `-hmac_key_check`, so CI would not catch it.

Both paths fetch the MAC and the digest by name, in the default library context, with no property query. Default properties such as `fips=yes`, `OpenSSL.fips_mode=` and providers loaded with `OpenSSL::Provider.load` affect both paths in the same way. An `OpenSSL::Digest` argument contributes only its name: `HMAC()` passes `EVP_MD_get0_name(md)` to `EVP_Q_mac()`.

### Tests

I added assertions to `test_singleton_methods` for an `OpenSSL::Digest` argument, empty data, agreement with the incremental interface, a `data#to_str` that modifies the key, and the exceptions above. They pass before and after the change. `test_singleton_methods_accept_what_new_accepts` is new. The zero-length key case from #538 is covered by `test_zero_length_key` and passes.

The full test suite passes on macOS arm64 against OpenSSL 3.6.5 (744 tests), OpenSSL 4.1.1 (744 tests) and LibreSSL 4.2.1 (724 tests, 47 skips), with 0 failures. It also passes in FIPS mode, run the way the CI's `test_fips` step runs it, against OpenSSL 3.6.5 built with `enable-fips` (732 tests, 0 failures), with its own FIPS provider and with the 3.6.4 provider installed with `-hmac_key_check`. I did not run OpenSSL 1.1.1, 3.0 or AWS-LC locally. The CI matrix covers them.
