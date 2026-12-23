Are We Fast Yet's Mandelbrot does all its work in one call per iteration (three nested `while` loops), so on master `mandelbrot` never reaches the call threshold. Times per iteration, 12 iterations, 3 invocations, M2 Pro, master 3732ab9a9f (AWFY harness, not benchmark-driver):

- `--zjit`: about 177 ms on every iteration.
- `--zjit --zjit-call-threshold=1`: about 177 ms for iterations 1 to 5, then about 80 ms from iteration 6.
- With "ZJIT: Compile and recompile back-edge-hot ISEQs promptly" (9f3de1e72 on `zjit-headline20` as fetched December 23; the branch was rebased since 98b8881e73, which carried the same title), `--zjit`: about 165 ms for iterations 1 and 2, then 75 to 77 ms from iteration 3. Its parent commit, 54eb3804c, stays at about 168 ms on every iteration, as master 8b26712bad does.

  Median of 5 processes per build, 12 iterations each, AWFY harness, inner size 220, `-O3` builds, macOS arm64 (M2 Pro); each round started once the 1-minute load average had stayed under 3 for a minute (1.7 to 2.4 at the starts).

  | iteration | 1 | 2 | 3 | 4 | 6 | 12 |
  |---|---:|---:|---:|---:|---:|---:|
  | master 8b26712bad | 167.6 | 169.0 | 167.2 | 168.5 | 167.3 | 168.4 |
  | 54eb3804c (parent) | 171.8 | 169.2 | 169.1 | 168.7 | 167.1 | 168.0 |
  | 9f3de1e72 (back-edge) | 163.5 | 167.4 | 76.5 | 76.8 | 75.3 | 75.3 |

A k-nucleotide counting method that runs once per worker stays in the interpreter even with `--zjit-call-threshold=1`: it compiles with no profile and side-exits early. The back-edge commit doesn't change this: the port on one worker with a 5M-nucleotide input takes 10.09 s with it, 10.28 s with its parent and 10.15 s on master (median of 5 runs each, same machine and gate). The counting loop's method still runs once, and the commit compiles it only on its next call.

Is entering compiled code at a loop header (OSR) planned for methods that are called only once?
