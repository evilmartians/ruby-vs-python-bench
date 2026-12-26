<!-- Posted as https://github.com/ruby/openssl/issues/1205 on December 26, 2026. Linux numbers from the quiet rerun of December 26,
     2026 (research/sessionsign/*/out-r2); macOS rows from the PR draft. -->

# Faster `HMAC.digest` and `HMAC.hexdigest` with `HMAC()`, in every supported library

This follows #1133. There you said you would rather not maintain two C implementations, because LibreSSL and AWS-LC don't have `EVP_MAC`. I looked for a way to make the class methods fast with a single implementation, and I think `HMAC()` is one.

### The idea

Implement `OpenSSL::HMAC.digest` and `.hexdigest` in C with the one-shot `HMAC()`. `.base64digest` calls `.digest`, so it follows. The instance API stays as it is.

- `HMAC()` exists in OpenSSL 1.1.1 and 3.x, LibreSSL and AWS-LC, so no `#ifdef` is needed.
- OpenSSL 3.0 deprecated everything in `<openssl/hmac.h>` except `HMAC()` (HMAC(3), HISTORY). It compiles with `OPENSSL_NO_DEPRECATED_3_0`.
- #371 moved these methods off `HMAC()` during the 3.0 deprecations. The code it removed wrote into `HMAC()`'s static buffer and ignored failure. A new version can use a stack buffer of `EVP_MAX_MD_SIZE` and check the result.

### Why a keyed instance doesn't cover these callers

In #1133 you suggested that Rails copy a keyed instance, and Rails main does this now (rails/rails#59430 and #59197). It works well when the key stays the same. Some callers change the key on every call:

- CSRF tokens in rack-protection, Roda's `route_csrf` and Rails 8.1 use a per-session secret as the key.
- aws-sigv4 derives its signing key with four chained HMACs, each keyed with the previous result.
- rotp uses one secret per user.

Others keep the same key but call the class methods, so each library would need its own change. Examples are rack-session's `Encryptor`, which is Sinatra's default cookie store, and Roda's `sessions` plugin: two `HMAC.digest` calls per cookie.

### Cost per call

I measured this with a prototype. Microseconds per call, HMAC-SHA256, 144-byte message, 50-byte key, benchmark-driver, median of 5 runs:

| | `HMAC.hexdigest` today | with `HMAC()` | speedup | keyed `dup`, today |
|---|---:|---:|---:|---:|
| OpenSSL 3.0.22 (Debian 12) | 8.16 | 1.77 | 4.6x | 2.21 |
| OpenSSL 3.5.10 (Debian 13) | 5.17 | 1.53 | 3.4x | 2.09 |
| OpenSSL 3.6.5 (macOS) | 3.22 | 0.98 | 3.3x | 1.33 |
| OpenSSL 4.1.1 (macOS) | 2.51 | 0.76 | 3.3x | 1.23 |
| LibreSSL 4.2.1 (macOS) | 1.79 | 1.25 | 1.4x | 1.23 |

With OpenSSL, the one-shot then costs less than copying a keyed instance. Each call also allocates one Ruby object instead of three.

Rows come from different setups, so compare within a row. Linux: official `ruby:3.4-bookworm` and `ruby:4.0-trixie` Docker images in an arm64 VM, Ruby 3.4.13 and 4.0.10. macOS: arm64, Ruby master. YJIT gives the same ratios, because the time is spent inside the library.

<details><summary>In Rails, Sinatra and Roda (OpenSSL 3.0.22)</summary>

Microseconds per call, YJIT, Ruby 3.4.13, median of 3 processes, which agree within 5%. The Rails main rows use the code from #59430 and #59197.

| | today | with `HMAC()` |
|---|---:|---:|
| Rails 8.1 `MessageVerifier#generate` | 10.5 | 3.7 |
| Rails 8.1 `MessageVerifier#verify` | 13.4 | 5.9 |
| Rails 8.1, page with 4 CSRF tokens | 38.4 | 10.7 |
| Rails main `MessageVerifier#generate` | 4.2 | 4.2 |
| Rails main, page with 4 CSRF tokens | 18.1 | 17.8 |
| rack-session `Encryptor#encrypt` | 17.0 | 9.5 |
| rack-session `Encryptor#decrypt` | 15.1 | 7.7 |
| rack-protection CSRF token | 15.1 | 7.7 |
| Whole Roda request (session read and write, one CSRF tag) | 84.8 | 47.1 |
| Whole Sinatra request (the same) | 114.3 | 85.8 |

Rails main doesn't call the class methods on these paths, so it doesn't change. With `HMAC()`, the plain one-shot calls in Rails 8.1 cost a little less than the keyed copy on main.

</details>

<details><summary>Correctness</summary>

- Output is identical to `HMAC.new(key, md).update(data).digest` on 11,400 random cases on OpenSSL 3.0.22, 3.5.10, 3.6.5 and 4.1.1, and on 10,200 on LibreSSL 4.2.1. The cases cover 17 algorithms given as names, an OID and `OpenSSL::Digest` objects, keys of 0 to 400 bytes and data of 0 to 2,000 bytes.
- Exceptions, and the order of the argument checks (key, digest, data), are the same as today. The fuzz script also prints the exception class for seven invalid calls, and ruby/openssl master and the prototype print the same on OpenSSL 3.0.22, 3.5.10 and 3.6.5.
- The test suite passes on OpenSSL 3.0.22, 3.5.10, 3.6.5 and 4.1.1, on LibreSSL 4.2.1, and in FIPS mode with the 3.6.5 and 3.6.4 providers.
- Not tested: OpenSSL 1.1.1, AWS-LC, and x86-64.

</details>

The scripts are in [this gist](https://gist.github.com/irinanazarova/cac9b99e5f3e169089021d9eefe90fb5): the two benchmark-driver files, the fuzz script and the framework benchmark.

### Open questions

1. **FIPS.** On OpenSSL 3, `HMAC()` is `EVP_Q_mac()`, which applies the FIPS provider's 112-bit key check when `-hmac_key_check` is set. As czj noted in #1133, the `EVP_PKEY` path skips that check in providers before 3.5.9, 3.6.5, 4.0.3 and 4.1.0. With such a provider, `HMAC()` rejects short keys that `HMAC.new` accepts. One option: when `HMAC()` fails, fall back to the `HMAC.new` path, so the class methods accept and raise exactly what they do today. The other option: raise, as newer providers already do on both paths. The prototype falls back. Which do you prefer?
2. **Subclasses.** Today the class methods call `new`, so a subclass that overrides `#initialize` or `#update` changes `.digest`. In C they would not, as before #371. Is that acceptable?
3. **Ractors.** With 8 Ractors in one process on OpenSSL 4.1.1, the one-shot stays 2.7x faster but scales a little worse: 47% per Ractor, against 54% today. I haven't found the cause yet.

Would you accept this direction for the class methods?
