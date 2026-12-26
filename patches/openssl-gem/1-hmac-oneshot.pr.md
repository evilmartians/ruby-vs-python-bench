# hmac: compute HMAC.digest and HMAC.hexdigest with HMAC()

`OpenSSL::HMAC.hexdigest(digest, key, data)` builds a full HMAC instance for every call: an `EVP_PKEY`, `EVP_DigestSignInit()`, and on OpenSSL 3 one more `EVP_PKEY_CTX` copy at the end. For a short message that setup is most of the cost. This PR implements `.digest` and `.hexdigest` in C with the one-shot `HMAC()`. The instance API does not change.

Some callers can't keep a keyed instance, because the key changes from call to call: CSRF tokens in rack-protection, Roda's `route_csrf` and Rails 8.1 (a per-session secret), aws-sigv4 (four chained HMACs, each keyed with the previous result) and rotp (one secret per user). Others keep the same key but call the class methods, such as rack-session's `Encryptor` and Roda's `sessions` plugin. Rails 8.1 calls them for `MessageVerifier` and CSRF tokens.

### Why `HMAC()` again (#371, #1133)

#371 moved these methods off `HMAC()` because OpenSSL 3.0 was deprecating the low-level HMAC API. In the end 3.0 deprecated everything in `<openssl/hmac.h>` except `HMAC()` (HMAC(3), HISTORY), and it compiles with `OPENSSL_NO_DEPRECATED_3_0`. Unlike `EVP_MAC` (#1133), it exists in every library this gem supports: OpenSSL 1.1.1 and 3.x, LibreSSL and AWS-LC. There is no `#ifdef`.

The code removed in #371 wrote into `HMAC()`'s static buffer and ignored failure. This version uses a stack buffer. If `HMAC()` fails, it falls back to the `HMAC.new` path, so the class methods accept and raise what they did before.

The fallback matters under FIPS. On OpenSSL 3, `HMAC()` is `EVP_Q_mac()`, which reaches the FIPS provider's public HMAC and its 112-bit key check (`-hmac_key_check`). The `EVP_PKEY` path skips that check in providers before 3.5.9, 3.6.5, 4.0.3 and 4.1.0, as czj noted in #1133. With the 3.6.4 provider and the check on, `HMAC()` alone rejects short keys that `HMAC.new` accepts. With the fallback the two agree. The CI FIPS job doesn't set `-hmac_key_check`, so the new `test_singleton_methods_accept_what_new_accepts` covers it.

### Cost per call

Microseconds per call for HMAC-SHA256 of a 144-byte message with a 50-byte key. Ruby master (`-O3`), macOS arm64, benchmark-driver, median of 5 runs. The benchmark files are attached.

| | OpenSSL 4.1.1 | this PR | OpenSSL 3.6.5 | this PR | LibreSSL 4.2.1 | this PR |
|---|---:|---:|---:|---:|---:|---:|
| `HMAC.hexdigest("SHA256", key, data)` | 2.51 | 0.76 | 3.22 | 0.98 | 1.79 | 1.25 |
| `HMAC.digest("SHA256", key, data)` | 2.53 | 0.76 | 3.17 | 1.03 | 1.75 | 1.24 |
| `HMAC.hexdigest`, 1,024 different keys and messages | 2.70 | 0.85 | 3.31 | 1.08 | 1.84 | 1.32 |
| `hmac.dup.update(data).hexdigest`, keyed instance | 1.23 | 1.22 | 1.33 | 1.34 | 1.23 | 1.23 |

YJIT and ZJIT give the same ratios (3.2x to 3.3x on 4.1.1), because the time is spent inside the library. With OpenSSL the one-shot now costs less than copying a keyed instance; with LibreSSL it costs about the same. Each call allocates one Ruby object instead of three.

With 8 worker processes on OpenSSL 4.1.1, both versions scale alike (about 80% per worker) and this PR stays 3.2x faster. With 8 Ractors in one process it stays 2.7x faster but scales a little worse (47% per worker against 54%); on 3.6.5 neither version scales well across Ractors. Not measured: OpenSSL 1.1.1 and 3.0, and Linux.

### Behaviour changes

- Output is identical to `HMAC.new(key, md).update(data).digest` on 11,400 random cases on OpenSSL 3.6.5 and 4.1.1, and 10,200 on LibreSSL 4.2.1: digests given as a name, an OID and an `OpenSSL::Digest`, keys of 0 to 400 bytes, data of 0 to 2,000 bytes.
- Exceptions, and the order of the checks (key, digest, data), are the same.
- A subclass that overrides `#initialize` or `#update` no longer affects the class methods, as before #371.
- `HMAC.base64digest` calls `.digest`, so it gets the same speedup.

### Tests

New assertions in `test_singleton_methods` (an `OpenSSL::Digest` argument, empty data, a `data#to_str` that modifies the key, the exceptions) and the new FIPS test. The full suite passes on OpenSSL 3.6.5 and 4.1.1 (744 tests), LibreSSL 4.2.1 (724), and in FIPS mode with the 3.6.5 and 3.6.4 providers (732), with 0 failures. Not run locally: OpenSSL 1.1.1, 3.0 and AWS-LC.
