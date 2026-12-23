# review-libressl-bd: µs per call, median of 5 rounds
1-minute load at round starts: 1.55 (threshold 3.0), 1.43 (threshold 3.0), 3.93 (threshold 5.0), 4.35 (threshold 5.0), 4.82 (threshold 5.0)

| benchmark | interp master | interp patched | interp speedup | yjit master | yjit patched | yjit speedup | zjit master | zjit patched | zjit speedup |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| hmac_hexdigest | 1.79 | 1.25 | 1.43x | 1.72 | 1.26 | 1.36x | 1.74 | 1.25 | 1.39x |
| hmac_digest | 1.75 | 1.24 | 1.41x | 1.73 | 1.25 | 1.39x | 1.73 | 1.25 | 1.39x |
| hmac_digest_digest_object | 1.65 | 1.16 | 1.42x | 1.63 | 1.15 | 1.41x | 1.62 | 1.17 | 1.38x |
| hmac_base64digest | 1.86 | 1.36 | 1.37x | 1.84 | 1.36 | 1.35x | 1.90 | 1.37 | 1.39x |
| hmac_keyed_dup_hexdigest | 1.23 | 1.23 | 1.00x | 1.23 | 1.25 | 0.98x | 1.22 | 1.24 | 0.99x |
| hmac_new_hexdigest | 1.72 | 1.72 | 1.00x | 1.79 | 1.75 | 1.02x | 1.74 | 1.76 | 0.99x |
| varied_rotate_only | 0.06 | 0.06 | 1.01x | 0.03 | 0.03 | 0.99x | 0.03 | 0.03 | 1.00x |
| varied_hexdigest | 1.84 | 1.32 | 1.40x | 1.80 | 1.30 | 1.38x | 1.82 | 1.29 | 1.41x |
| varied_digest | 1.82 | 1.30 | 1.40x | 1.80 | 1.29 | 1.40x | 1.82 | 1.29 | 1.42x |
| varied_new_hexdigest | 1.84 | 1.84 | 1.00x | 1.81 | 1.85 | 0.97x | 1.80 | 1.78 | 1.02x |

per-round speedup ranges (patched i/s / master i/s):
  hmac_hexdigest: interp 1.38-1.46, yjit 1.35-1.47, zjit 1.34-1.45
  hmac_digest: interp 1.32-1.46, yjit 1.36-1.48, zjit 1.22-1.51
  hmac_digest_digest_object: interp 1.39-1.47, yjit 1.28-1.42, zjit 1.32-1.51
  hmac_base64digest: interp 1.35-1.39, yjit 1.29-1.55, zjit 1.29-1.42
  hmac_keyed_dup_hexdigest: interp 0.99-1.08, yjit 0.94-1.07, zjit 0.95-1.04
  hmac_new_hexdigest: interp 0.92-1.03, yjit 0.95-1.09, zjit 0.97-1.06
  varied_rotate_only: interp 0.99-1.15, yjit 0.84-1.06, zjit 0.91-1.13
  varied_hexdigest: interp 1.28-1.50, yjit 1.30-1.42, zjit 1.27-1.47
  varied_digest: interp 1.39-1.40, yjit 1.38-1.49, zjit 1.37-1.49
  varied_new_hexdigest: interp 0.94-1.01, yjit 0.94-1.05, zjit 0.98-1.04
