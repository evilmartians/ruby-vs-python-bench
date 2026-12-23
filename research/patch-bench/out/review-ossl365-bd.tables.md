# review-ossl365-bd: µs per call, median of 5 rounds
1-minute load at round starts: 3.76 (threshold 5.0), 1.88 (threshold 3.0), 3.51 (threshold 3.0), 1.52 (threshold 3.0), 1.77 (threshold 3.0)

| benchmark | interp master | interp patched | interp speedup | yjit master | yjit patched | yjit speedup | zjit master | zjit patched | zjit speedup |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| hmac_hexdigest | 3.22 | 0.98 | 3.29x | 3.14 | 0.98 | 3.19x | 3.16 | 1.01 | 3.15x |
| hmac_digest | 3.17 | 1.03 | 3.08x | 3.14 | 0.98 | 3.21x | 3.12 | 0.98 | 3.19x |
| hmac_digest_digest_object | 3.11 | 0.93 | 3.33x | 3.12 | 0.93 | 3.35x | 3.00 | 0.94 | 3.19x |
| hmac_base64digest | 3.36 | 1.08 | 3.10x | 3.29 | 1.09 | 3.02x | 3.39 | 1.11 | 3.05x |
| hmac_keyed_dup_hexdigest | 1.33 | 1.34 | 0.99x | 1.36 | 1.35 | 1.01x | 1.31 | 1.32 | 0.99x |
| hmac_new_hexdigest | 3.09 | 3.22 | 0.96x | 3.28 | 3.12 | 1.05x | 3.17 | 3.23 | 0.98x |
| varied_rotate_only | 0.06 | 0.06 | 1.01x | 0.03 | 0.03 | 0.89x | 0.03 | 0.03 | 1.02x |
| varied_hexdigest | 3.31 | 1.08 | 3.06x | 3.20 | 1.15 | 2.79x | 3.43 | 1.05 | 3.27x |
| varied_digest | 3.28 | 1.08 | 3.04x | 3.23 | 1.05 | 3.08x | 3.40 | 1.09 | 3.12x |
| varied_new_hexdigest | 3.43 | 3.31 | 1.04x | 3.24 | 3.37 | 0.96x | 3.34 | 3.22 | 1.04x |

per-round speedup ranges (patched i/s / master i/s):
  hmac_hexdigest: interp 2.78-3.49, yjit 3.11-3.19, zjit 3.04-3.25
  hmac_digest: interp 2.65-3.25, yjit 3.15-3.31, zjit 3.11-3.31
  hmac_digest_digest_object: interp 3.27-3.52, yjit 2.88-3.51, zjit 3.19-3.32
  hmac_base64digest: interp 2.95-3.19, yjit 2.91-3.09, zjit 2.88-3.26
  hmac_keyed_dup_hexdigest: interp 0.88-1.01, yjit 0.95-1.13, zjit 0.99-1.01
  hmac_new_hexdigest: interp 0.93-1.00, yjit 0.99-1.07, zjit 0.97-1.01
  varied_rotate_only: interp 0.92-1.02, yjit 0.85-1.15, zjit 0.99-1.04
  varied_hexdigest: interp 2.98-3.08, yjit 2.64-3.23, zjit 3.04-3.30
  varied_digest: interp 3.01-3.16, yjit 3.05-3.24, zjit 2.52-3.27
  varied_new_hexdigest: interp 1.00-1.07, yjit 0.96-1.01, zjit 0.99-1.05
