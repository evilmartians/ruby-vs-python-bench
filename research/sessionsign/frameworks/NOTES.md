# HMAC in Rails, Sinatra and Roda, with and without the one-shot patch (December 25, 2026)

`bench.rb`, run by `run.sh 3 interp yjit`: Ruby master 8b26712bad (-O3), openssl gem 4.1.0 from
ruby/openssl master (`gem master`) and from the patched branch (`patched`), OpenSSL 3.6.5, macOS
arm64. Each case is the median of 7 samples of about 0.3 s; the table shows the median of 3
processes, alternating order per round. Load 3.5 to 4.8. Raw output in `out/`.

What each case runs:

- `rails81-*`: ActiveSupport 8.1.4.1 `MessageVerifier`, which calls the one-shot
  `OpenSSL::HMAC.hexdigest`. `csrf-page` is 8.1's `csrf_token_hmac` for a page with four tokens:
  four one-shot `OpenSSL::HMAC.digest` calls.
- `railsmain-*`: Rails main after #59430 (verifier keeps one keyed `OpenSSL::HMAC` and calls
  `dup.update(data).hexdigest`) and #59197 (CSRF keys once per request, `@_csrf_token_hmac`, and
  copies the instance per identifier). The code is copied from Rails main; the bench raises if the
  8.1 and main signatures differ.
- `sinatra-session-*`: rack-session 2.1.1 `Encryptor`, two one-shot HMACs per call.
  `sinatra-csrf-token`: rack-protection 4.2.2 `token_hmac`.
- `roda-request`, `sinatra-request`: a whole request through `Rack::MockRequest` that reads and
  writes the session cookie and renders one CSRF token. Roda 3.111.0 (`sessions`, `route_csrf`),
  Sinatra 4.2.2 (`Rack::Session::Cookie`, rack-protection).

## Results, ns per call

| Case | interp: gem master | patched | speedup | YJIT: gem master | patched | speedup |
|---|---:|---:|---:|---:|---:|---:|
| rails81-generate | 7,021 | 3,467 | 2.03x | 6,685 | 3,211 | 2.08x |
| railsmain-generate | 4,177 | 4,095 | 1.02x | 3,791 | 3,732 | 1.02x |
| rails81-verify | 9,348 | 5,611 | 1.67x | 8,220 | 4,532 | 1.81x |
| railsmain-verify | 6,257 | 6,166 | 1.01x | 5,216 | 5,209 | 1.00x |
| rails81-csrf-page | 21,772 | 8,965 | 2.43x | 21,708 | 8,583 | 2.53x |
| railsmain-csrf-page | 13,424 | 13,248 | 1.01x | 13,245 | 12,507 | 1.06x |
| sinatra-session-encrypt | 13,536 | 9,711 | 1.39x | 12,776 | 8,688 | 1.47x |
| sinatra-session-decrypt | 9,324 | 5,747 | 1.62x | 8,791 | 5,084 | 1.73x |
| sinatra-csrf-token | 14,592 | 10,992 | 1.33x | 11,303 | 7,473 | 1.51x |
| roda-request | 69,375 | 50,074 | 1.39x | 58,086 | 38,710 | 1.50x |
| sinatra-request | 128,291 | 118,190 | 1.09x | 85,673 | 73,293 | 1.17x |

The three processes per cell agree within 3%, except one patched YJIT csrf-page round (10,408).

## Findings

**With the patch, Rails 8.1's one-shot code is faster than Rails main's keyed copies.** Generate:
3.5 µs against 4.1; verify: 5.6 against 6.2; a page with four CSRF tokens: 9.0 against 13.2
(interpreter). Without the patch the order reverses: 8.1 takes 7.0, 9.3 and 21.8.

**Rails main gains nothing from the patch** (1.00x to 1.06x), as expected: it no longer calls the
one-shot methods on these paths.

**Sinatra and Roda call the one-shot methods on every request and gain 1.3x to 1.7x per call.**
Neither has a keyed-instance workaround.

**A whole Roda request with a session and a CSRF token is 1.39x faster (interpreter) and 1.50x
(YJIT).** A Sinatra request: 1.09x and 1.17x; Sinatra's own routing and middleware stack make the
HMAC share smaller.

## Linux, OpenSSL 3.0 and 3.5 (December 25, 2026, evening)

`linux/run.sh`: official Docker images under OrbStack on the same Mac (aarch64 Linux VM), each
building ruby/openssl master and the patched branch against the image's own libssl. Output in
`linux/out/`.

- `ruby:3.4-bookworm`: Debian 12, OpenSSL 3.0.22, Ruby 3.4.13.
- `ruby:4.0-trixie`: Debian 13, OpenSSL 3.5.10, Ruby 4.0.10.

**Both test suites pass on both images:** 0 failures and 0 errors for master and patched (727/728
tests on 3.0.22, 749/750 on 3.5.10; the extra test is the patch's own). **The one-shot fuzz
passes on both**: "ok 11400 cases".

**The one-shot is 4.2x to 5.1x faster on OpenSSL 3.0 and 2.9x to 3.5x on 3.5** (benchmark-driver,
`patches/openssl-gem/1-hmac-oneshot.bench.yml`, median of 5):

| Call | 3.0.22 master | patched | speedup | 3.5.10 master | patched | speedup |
|---|---:|---:|---:|---:|---:|---:|
| `HMAC.hexdigest` | 118,709 i/s | 543,642 | 4.58x | 186,326 | 631,619 | 3.39x |
| `HMAC.digest` | 116,195 | 566,162 | 4.87x | 186,184 | 627,867 | 3.37x |
| `HMAC.digest`, Digest object | 120,940 | 611,630 | 5.06x | 198,458 | 703,399 | 3.54x |
| `HMAC.base64digest` | 114,801 | 486,933 | 4.24x | 180,852 | 531,557 | 2.94x |
| keyed instance, `dup` + hexdigest | 442,090 | 451,695 | 1.02x | 433,065 | 472,854 | 1.09x |
| `HMAC.new` + hexdigest | 120,732 | 118,523 | 0.98x | 187,920 | 196,317 | 1.04x |

**The frameworks gain more on OpenSSL 3.0 than on macOS**, ns per call, YJIT, median of 3:

| Case | 3.0.22 master | patched | speedup | 3.5.10 master | patched | speedup |
|---|---:|---:|---:|---:|---:|---:|
| rails81-generate | 11,034 | 3,682 | 3.00x | 7,897 | 3,548 | 2.23x |
| railsmain-generate | 4,244 | 4,312 | 0.98x | 4,244 | 4,173 | 1.02x |
| rails81-verify | 14,077 | 5,891 | 2.39x | 9,568 | 5,432 | 1.76x |
| railsmain-verify | 6,527 | 6,482 | 1.01x | 6,407 | 6,325 | 1.01x |
| rails81-csrf-page | 39,600 | 11,172 | 3.54x | 30,006 | 8,806 | 3.41x |
| railsmain-csrf-page | 19,126 | 18,324 | 1.04x | 24,032 | 23,856 | 1.01x |
| sinatra-session-encrypt | 17,315 | 9,829 | 1.76x | 13,589 | 8,057 | 1.69x |
| sinatra-session-decrypt | 16,091 | 8,005 | 2.01x | 11,614 | 6,696 | 1.73x |
| sinatra-csrf-token | 15,868 | 7,899 | 2.01x | 11,818 | 6,345 | 1.86x |
| roda-request | 89,729 | 47,543 | 1.89x | 65,723 | 39,213 | 1.68x |
| sinatra-request | 117,149 | 88,011 | 1.33x | 93,388 | 77,259 | 1.21x |

The 3.0.22 processes agree within 12%. The 3.5.10 run was noisier (spread up to 59% on
railsmain-csrf-page and 48% on sinatra-session-encrypt), so read its framework rows as
direction; its benchmark-driver rows are medians of 5 and steadier.

**The Rails ordering holds on Linux:** on OpenSSL 3.0, 8.1 with the patch takes 3.7 µs to generate
and 11.2 µs for the CSRF page, against Rails main's 4.3 and 18.3.

These are an aarch64 VM on a Mac. Most production servers are x86-64; we have not measured there.

## Quiet rerun (December 26, 2026, 1:39 to 2:10 am)

The same scripts after the overnight PGO rounds, with load 1.5 to 2.9: macOS with 5 rounds
(`out-r2/`), both Linux images with 3 (`../linux/out-r2/`). **Every result repeats.** The
processes now agree within 7% on macOS, within 5% on OpenSSL 3.0.22 and within 13% on 3.5.10.
The first run's OpenSSL 3.5.10 noise is gone.

| Case (YJIT, µs) | macOS 3.6.5 master | patched | 3.0.22 master | patched | 3.5.10 master | patched |
|---|---:|---:|---:|---:|---:|---:|
| rails81-generate | 6.4 | 3.2 | 10.5 | 3.7 | 7.2 | 3.5 |
| railsmain-generate | 3.6 | 3.6 | 4.2 | 4.2 | 4.1 | 4.1 |
| rails81-verify | 8.0 | 4.5 | 13.4 | 5.9 | 9.4 | 5.4 |
| railsmain-verify | 5.1 | 5.0 | 6.4 | 6.4 | 6.1 | 6.2 |
| rails81-csrf-page | 21.0 | 8.4 | 38.4 | 10.7 | 26.4 | 8.8 |
| railsmain-csrf-page | 12.7 | 12.6 | 18.1 | 17.8 | 19.3 | 18.9 |
| sinatra-session-encrypt | 12.1 | 8.5 | 17.0 | 9.5 | 12.5 | 7.8 |
| sinatra-session-decrypt | 8.3 | 4.9 | 15.1 | 7.7 | 10.9 | 6.4 |
| sinatra-csrf-token | 10.7 | 7.2 | 15.1 | 7.7 | 10.4 | 6.0 |
| roda-request | 55.2 | 37.2 | 84.8 | 47.1 | 60.3 | 38.2 |
| sinatra-request | 81.8 | 69.9 | 114.3 | 85.8 | 87.2 | 71.2 |

benchmark-driver, `HMAC.hexdigest`: 3.0.22 from 122,489 to 563,805 i/s (4.60x), 3.5.10 from
193,324 to 652,166 (3.37x); keyed `dup` 1.00x and 1.01x. Test suites and the fuzz pass again on
both images.

**A correction to the caller list:** rack-session's `Encryptor` and Roda's `sessions` plugin key
both HMACs with fixed app secrets (`@cipher_secret`, `@hmac_secret`); the per-cookie random value
is the data. They could keep a keyed instance. The callers whose key changes per call are the CSRF
tokens (rack-protection, Roda `route_csrf`, Rails 8.1: a per-session secret), aws-sigv4 and rotp.
