# hmac: compute HMAC.digest and HMAC.hexdigest with HMAC()

Closes #1205.

Callers that run on every request, such as CSRF tokens, session cookies and AWS request signing, spend most of each `OpenSSL::HMAC.hexdigest` call on OpenSSL 3 and 4 setting up an `OpenSSL::HMAC` instance. This PR computes `.digest` and `.hexdigest` with the one-shot `HMAC()` instead, so they run 3.3x faster on OpenSSL 4.1.1 and 3.6.5, and 1.4x on LibreSSL 4.2.1. `.base64digest` calls `.digest`, so it speeds up too. Output doesn't change.

### For review

1. **Fallback or raise?** If `HMAC()` fails, the class methods take the `HMAC.new` path, so they accept the same keys and raise the same errors as `HMAC.new`. This matters in two cases:
   - **FIPS providers without openssl/openssl#30150** (versions in the comment above `ossl_hmac_oneshot()`) reject keys under 14 bytes in `HMAC()` but not in `HMAC.new`. Providers with the fix reject them on both paths. The 3.4.6, 3.5.7, 3.6.2 and 4.0.1 FIPS jobs here run this case, because `make install_fips` turns `hmac-key-check` on.
   - **Digests `HMAC()` rejects, such as SHAKE256:** the fallback raises `HMAC.new`'s exact error.

   Raising instead saves about 20 lines, at the cost of both differences.
2. **Subclasses:** overriding `HMAC.new`, `#initialize`, `#<<`, `#digest` or `#hexdigest` no longer affects the class methods. That was also true before #371.

### For callers

- **Output, encodings, exception classes and messages stay the same,** except for the order described below.
- **`HMAC.new`, `#initialize`, `#<<`, `#digest` and `#hexdigest` are no longer called**, so overrides in subclasses or prepended modules, and test stubs on them, don't see these calls.
- **Non-String data raises `TypeError` before the HMAC is set up**, so it comes before an `HMACError` that `HMAC.new` would have raised, for example with SHAKE256. An unknown digest name still raises `DigestError` first.
- **`Method#parameters` returns `[[:req], [:req], [:req]]`** (it was `[[:req, :digest], [:req, :key], [:req, :data]]`).

### Evidence

Microseconds per `HMAC.hexdigest("SHA256", key, data)` call. The message is 144 bytes and the key 50 bytes, on Ruby master on macOS arm64. Each figure is the median of 5 benchmark-driver runs. #1205 has the scripts and more cases.

| | OpenSSL 4.1.1 | OpenSSL 3.6.5 | LibreSSL 4.2.1 |
|---|---:|---:|---:|
| master | 2.51 | 3.22 | 1.79 |
| this PR | 0.76 | 0.98 | 1.25 |

Each call allocates two fewer Ruby objects, one instead of three for a digest name like `"SHA256"`. With 8 Ractors on 4.1.1, this PR stays 2.7x faster, though it scales a little worse per Ractor than master: 47% against 54%.

**Compared with master, the class methods gave the same results and raised the same errors in every case run, all with String arguments:**
- 37 digest forms, 6 keys and 3 data sizes on OpenSSL 3.6.5, 4.1.1 and LibreSSL 4.2.1;
- 66 cases under the 3.6.4 and 3.6.5 FIPS providers, each with `hmac-key-check` on and off.

**The full test suite passes locally, with 0 failures:**
- OpenSSL 3.6.5 and 4.1.1: 744 tests;
- LibreSSL 4.2.1: 724 tests;
- FIPS, with the 3.6.4 provider (check on) and the 3.6.5 provider (check on and off): 732 tests.

Not run locally: OpenSSL 1.1.1, OpenSSL 3.0 to 3.5, and AWS-LC.
