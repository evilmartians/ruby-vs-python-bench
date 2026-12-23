# review-ossl4-bd: µs per call, median of 5 rounds
1-minute load at round starts: 4.00 (threshold 5.0), 4.15 (threshold 5.0), 3.79 (threshold 5.0), 4.20 (threshold 5.0), 2.07 (threshold 3.0)

| benchmark | interp master | interp patched | interp speedup | yjit master | yjit patched | yjit speedup | zjit master | zjit patched | zjit speedup |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| hmac_hexdigest | 2.51 | 0.76 | 3.32x | 2.49 | 0.77 | 3.25x | 2.48 | 0.76 | 3.26x |
| hmac_digest | 2.53 | 0.76 | 3.33x | 2.48 | 0.75 | 3.31x | 2.50 | 0.77 | 3.26x |
| hmac_digest_digest_object | 2.48 | 0.71 | 3.50x | 2.42 | 0.71 | 3.39x | 2.45 | 0.72 | 3.42x |
| hmac_base64digest | 2.66 | 0.87 | 3.07x | 2.59 | 0.87 | 2.97x | 2.58 | 0.86 | 2.99x |
| hmac_keyed_dup_hexdigest | 1.23 | 1.22 | 1.01x | 1.23 | 1.22 | 1.00x | 1.22 | 1.22 | 1.00x |
| hmac_new_hexdigest | 2.49 | 2.51 | 0.99x | 2.52 | 2.52 | 1.00x | 2.53 | 2.53 | 1.00x |
| varied_rotate_only | 0.06 | 0.06 | 1.00x | 0.03 | 0.03 | 1.01x | 0.03 | 0.03 | 1.00x |
| varied_hexdigest | 2.70 | 0.85 | 3.17x | 2.65 | 0.83 | 3.20x | 2.60 | 0.81 | 3.23x |
| varied_digest | 2.69 | 0.85 | 3.16x | 2.58 | 0.81 | 3.18x | 2.61 | 0.81 | 3.24x |
| varied_new_hexdigest | 2.64 | 2.66 | 0.99x | 2.60 | 2.60 | 1.00x | 2.60 | 2.60 | 1.00x |

per-round speedup ranges (patched i/s / master i/s):
  hmac_hexdigest: interp 3.26-3.38, yjit 3.19-3.28, zjit 3.21-3.31
  hmac_digest: interp 3.27-3.49, yjit 3.30-3.35, zjit 3.11-3.34
  hmac_digest_digest_object: interp 3.36-3.66, yjit 3.35-3.56, zjit 3.26-3.44
  hmac_base64digest: interp 2.68-3.11, yjit 2.93-3.05, zjit 2.95-3.10
  hmac_keyed_dup_hexdigest: interp 0.97-1.02, yjit 0.99-1.03, zjit 0.99-1.01
  hmac_new_hexdigest: interp 0.98-1.02, yjit 0.98-1.01, zjit 0.95-1.02
  varied_rotate_only: interp 0.97-1.02, yjit 0.99-1.02, zjit 0.96-1.01
  varied_hexdigest: interp 3.11-3.47, yjit 3.11-3.35, zjit 3.19-3.23
  varied_digest: interp 3.06-3.33, yjit 3.18-3.41, zjit 3.12-3.26
  varied_new_hexdigest: interp 0.97-1.01, yjit 1.00-1.11, zjit 0.97-1.02
