Are We Fast Yet's Mandelbrot does all its work in one call per iteration (three nested `while` loops), so on master `mandelbrot` never reaches the call threshold. Times per iteration, 12 iterations, 3 invocations, M2 Pro, master 3732ab9a9f (AWFY harness, not benchmark-driver):

- `--zjit`: about 177 ms on every iteration.
- `--zjit --zjit-call-threshold=1`: about 177 ms for iterations 1 to 5, then about 80 ms from iteration 6.
- With this change: [TO MEASURE: Mandelbrot iterations 1-12, zjit-headline20 at 98b8881e73 vs master, --zjit]

A k-nucleotide counting method that runs once per worker stays in the interpreter even with `--zjit-call-threshold=1`: it compiles with no profile and side-exits early. [TO MEASURE: k-nucleotide, zjit-headline20 at 98b8881e73 vs master, --zjit]

Is entering compiled code at a loop header (OSR) planned for methods that are called only once?
