# AWFY Mandelbrot and the Ruby JITs' call-count trigger

Checked December 22, 2026, on an M2 Pro (10 cores), Ruby master 8b26712bad
(`opt/ruby-master-fresh`), CPython main 096bd53 (`opt/python-main`, built with
`--enable-experimental-jit=yes-off`). Re-derived from source and stats before reading
`research/workloads.md` and `research/jit.md`.

## Verdict

The gap is real in Ruby, and our harness did not create it. The earlier explanation was half
right:

| Earlier claim | Holds? | Evidence |
|---|---|---|
| Mandelbrot's hot method is called 12 times | Yes | `Mandelbrot#inner_benchmark_loop` calls `mandelbrot(size)` once per outer iteration; `bench/run.py` runs 12 |
| 12 is under the default threshold of 30, so it never compiles | Yes | `--yjit-log` and `--zjit-log-compiled-iseqs` are empty at 12 iterations; `mandelbrot` compiles on exactly the 30th call (29 iterations: not compiled, 30: compiled) |
| YJIT and ZJIT have no loop-triggered compilation and no OSR | Yes, on master | `vm.c` counts only method entries; no back-edge counter or OSR in `yjit/src` or `zjit/src` |
| With threshold 1 it roughly halves | Yes | 172 ms to 80 ms (YJIT) and 78 ms (ZJIT) per iteration, wall clock |
| CPython's JIT starts from hot backward jumps | Yes, as a mechanism | `JUMP_BACKWARD_JIT` in `Python/bytecodes.c`, counter 4000 |
| ...and that is why Python wins Mandelbrot | **No** | CPython with the JIT off is as fast (95.2 ms) as with it on (97.0 ms). CPython 3.16's interpreter wins, not its JIT |
| The k-nucleotide port has the same issue | Yes, partly | `count_frequencies` runs once per worker and never compiles; its blocks do. YJIT threshold 1 saves about 12% of cycles; ZJIT threshold 1 saves nothing |

So the honest sentence is: Ruby's interpreter is about 1.8 times slower than CPython 3.16's on
this float loop, both Ruby JITs would beat CPython by about 17% once they compile it, and with
fewer than 30 calls they never do.

## 1. Our harness against the standard AWFY setup

AWFY's harness takes `benchmark outer-iterations inner-size`. For Mandelbrot the inner size is
the image size, not a repeat count: `mandelbrot.rb` overrides `inner_benchmark_loop` to call
`mandelbrot(inner_iterations)` once. So the hot method is called once per outer iteration, in
every language port (the Python port does the same).

| Setup | Outer iterations | Inner size | Calls to `mandelbrot` |
|---|---|---|---|
| Ours (`bench/run.py`, `run_candidates.py`) | 12 | 220 | 12 |
| AWFY `rebench.conf`, `Ruby-jit` (`--yjit`, Ruby 4.0.9) | 5 (`VERY_SLOW_VM`) | 500 | 5 |
| AWFY `rebench.conf`, `Ruby-int`, `Python-int` (CPython 3.13) | 5 | 500 | 5 |
| AWFY `rebench.conf`, `Java-jit`, `Node-jit`, `PyPy-jit`, C# | 100 (`FAST_VM`) | 500 | 100 |

`src/awfy` is at 18be356 (December 18, 2026). Its `rebench.conf` reports to rebench.dev under
the project "Are We Fast Yet", so the published `Ruby-jit` Mandelbrot numbers come from 5 calls
and are interpreter numbers too. Our setup calls the method more often than the standard one,
not less. Only the `FAST_VM` class (100 iterations) would cross the threshold, at iteration 30.
AWFY's README and `docs/performance.md` say results are "peak performance ... after warmup and
compilation of the benchmark code is completed"; for an OSR-less JIT with a threshold of 30, 5 or
12 iterations cannot meet that.

The inner size does not matter for compilation: it changes the work per call, not the number of
calls. The other AWFY benchmarks call their methods many times per iteration, so only Mandelbrot
is exposed (NBody also overrides `inner_benchmark_loop`, but loops over `advance`).

## 2. Stats

All runs: `src/awfy/benchmarks/Ruby/harness.rb Mandelbrot N 220`.

Which ISEQs compile (`--yjit-log`, `--zjit-log-compiled-iseqs`):

- 12 iterations, default flags: nothing at all compiles in either JIT. YJIT stats:
  `compiled_iseq_count: 0`, `yjit_insns_count: 0`. ZJIT: `compiled_iseq_count: 0`.
- 28 or 29 iterations (inner 1): `mandelbrot` not compiled. 30 or 31: compiled (YJIT logs 160
  blocks for it, ZJIT logs it once).
- Threshold 1: `mandelbrot` compiles on the first call. YJIT: 23 ISEQs, 5 exits in the whole
  run, 1.31 billion instructions in JIT code. ZJIT: 30 ISEQs, 46 side exits. ZJIT with threshold
  1 compiles with no profile at all (`update_profile_threshold` in `zjit/src/options.rs`), so its
  `no_profile_send` exits (34) are expected.

Compiled code still calls C for float math. ZJIT at threshold 1: `rb_float_mul` 44.7M,
`rb_float_plus` 33.0M, `rb_float_minus` 11.4M, `Float#>` 11.1M (not inlined). YJIT: `Float#>`
19.0M C calls, not inlined. That is the next gap after warm-up (ruby/ruby#18055, "Implement ZJIT
FPR float fast paths", is open).

CPU counters from `/usr/bin/time -l`, per iteration, computed as (60-iteration run minus
30-iteration run) / 30, so startup and warm-up cancel (`cycles.txt`):

| Config | Cycles per iteration | Instructions per iteration |
|---|---|---|
| Ruby interpreter | 0.588 B | 1.56 B |
| `--yjit` (compiles at iteration 30) | 0.276 B | 1.36 B |
| `--zjit` (compiles at iteration 30) | 0.264 B | 1.32 B |
| `--yjit --yjit-call-threshold=1` | 0.274 B | 1.36 B |
| `--zjit --zjit-call-threshold=1` | 0.276 B | 1.32 B |
| `--zjit --zjit-call-threshold=2 --zjit-num-profiles=1` | 0.261 B | 1.32 B |
| CPython, JIT off | 0.322 B | 1.90 B |
| CPython, JIT on | 0.332 B | 2.31 B |

Instructions alone hide the gain: compiled Ruby retires only 13% fewer instructions than the
interpreter but needs 53% fewer cycles. The interpreter's problem here is instructions per
cycle (2.7 against 4.9), so check cycles or time, not instructions, for this benchmark.

Wall clock, after the rerun finished (`time_mandelbrot.py`, 5 rounds, configs shuffled per
round, 40 iterations per process; load average 12.5 at start and 19.2 at end on 10 cores, so
other work was running; per-run medians agree within 2%):

| Config | Iterations 1-12 | Iterations 31-40 |
|---|---|---|
| Ruby interpreter | 172.5 ms | 172.0 ms |
| `--yjit` | 173.3 ms | 80.2 ms |
| `--yjit --yjit-call-threshold=1` | 80.8 ms | 80.1 ms |
| `--zjit` | 172.5 ms | 78.0 ms |
| `--zjit --zjit-call-threshold=1` | 79.6 ms | 78.3 ms |
| CPython 3.16a, JIT off | 95.2 ms | 95.2 ms |
| CPython 3.16a, JIT on | 97.1 ms | 97.0 ms |

`results/awfy.json` (December 21) agrees on the first column: interpreter 170.5, YJIT 169.9,
ZJIT 169.5, CPython 93.6, CPython JIT 95.6 ms. Homebrew's Python 3.14.5 took 191 ms there, slower
than Ruby's interpreter (and noisy). I did not trace which change between the two builds
makes the difference; our 3.16a build is PGO+LTO.

## 3. How each runtime decides to compile

**YJIT** (`vm.c`, `yjit_compile_slowpath`, `rb_yjit_threshold_hit`): `jit_data->entry_calls` is
incremented on each entry to an ISEQ from the interpreter (`jit_exec`, reached from `JIT_EXEC`
after sends and `invokeblock`); exception-handler entries have their own counter. At
`rb_yjit_call_threshold` (30, raised to 120 once 40,000 ISEQs are live; `yjit/src/options.rs`,
`yjit/src/yjit.rs`) it compiles, unless the ISEQ took more than `--yjit-cold-threshold` (200K)
global calls to get its last 20. Compiled code is entered only at method entry or a catch-table
entry. Backward branches in YJIT code only check interrupts (`yjit/src/codegen.rs`, "Check for
interrupts, but only on backward branches that may create loops"). No back-edge counter, no
OSR.

**ZJIT** (`vm.c`, `zjit_compile_slowpath`; `zjit/src/options.rs`): at
`rb_zjit_profile_threshold` (call 25 = 30 minus `--zjit-num-profiles` 5) the ISEQ is rewritten to
profiling instructions; at `rb_zjit_call_threshold` (30) it compiles. Threshold 1 skips
profiling. Side exits return to the interpreter for the rest of that call; there is no re-entry
into JIT code until the next call. `zjit/src/hir.rs` computes back edges and loop info for
optimization only. No back-edge counter, no OSR on master.

**CPython** (096bd53, `Python/bytecodes.c`, `Include/internal/pycore_backoff.h`):
`JUMP_BACKWARD` specializes to `JUMP_BACKWARD_JIT` when the JIT is on. Its `_JIT` micro-op
counts down a backoff counter starting at `JUMP_BACKWARD_INITIAL_VALUE` (4000; "a prime
number-1"); when it fires, the tracer records a trace from the loop and inserts
`ENTER_EXECUTOR` at the backward jump, so a loop that is already running enters JIT code on its
next iteration. Function entry has its own trigger, `RESUME_CHECK_JIT` at 8190
(`RESUME_INITIAL_VALUE`, "2-4x of JUMP_BACKWARD_INITIAL_VALUE" so loop traces form first). Side
exits warm up separately (`SIDE_EXIT_INITIAL_VALUE`, 4000). On this benchmark the trace gains
nothing: tier 1's float specializations (`BINARY_OP_MULTIPLY_FLOAT` and friends) already do the
work.

## 4. Upstream

- **Shopify/ruby#520**, "YJIT: Improved JIT trigger heuristics" (Maxime Chevalier-Boisvert, July
  2023, closed). Discusses adding backward-branch counts to the call threshold, as HotSpot,
  JavaScriptCore and Truffle do, and notes that "Ruby loops are usually method calls". Closed
  without loop counters. The thread also covers threshold scaling for large apps; master
  today has the 30/120 rule.
- **Shopify/ruby#1030**, "ZJIT: ruby-bench perf burndown" (Takashi Kokubun, open, updated
  December 18, 2026). Commit c19 on branch `k0kubun/ruby` `zjit-headline20`, 98b8881e73, "ZJIT:
  Compile and recompile back-edge-hot ISEQs promptly". It adds `JIT_BACKEDGE(dst)` to `jump`,
  `branchif`, `branchunless` and `branchnil` in `insns.def`; every 256th interpreter backward
  branch (a global counter) counts as one call for the current ISEQ, up to threshold minus 1, and
  turns on profiling at the profile threshold. The next real call then compiles. It is not OSR:
  the running call stays in the interpreter. The issue says it moved hexapdf from 0.966x to
  1.063x of YJIT. The same issue records a dropped variant, 67b8dcffd9 ("Recompile
  loop-containing ISEQs promptly after exit"), that regressed hexapdf. I found no ruby/ruby PR
  for c19 yet.
- **Shopify/ruby#966**, "ZJIT: Compile exception handlers" (open): says ZJIT "probably need[s]
  to support some sort of OSR" to resume caller frames in JIT code after a longjmp. Exception
  context, but the same machinery (entering JIT code mid-method) is what a once-called loop needs.
- **Shopify/ruby#909**, "ZJIT: Lightweight Frames" (closed): lists OSR into the interpreter as a
  consumer of frame metadata (the exit direction, which ZJIT already has).
- **ruby/ruby#18205**, "YJIT: Handle interrupts inline at backward branches" (Benoit Daloze,
  closed): backward-branch codegen, unrelated to triggering.
- Searches of bugs.ruby-lang.org, ruby/ruby and Shopify/ruby for OSR, on-stack replacement,
  back edge and loop thresholds found nothing else. Web searches for RubyKaigi material
  (Max Bernstein's and Takashi Kokubun's 2026 ZJIT talks) turned up no OSR plan; I did not
  watch the talks or read the full slides.

## 5. Which fix is fair

**Harness: not the cause, but it decides what we report.** Our 12 iterations are more than
AWFY's own 5. Raising iterations for every language to 60 and scoring the second half would
report the compiled steady state (80 ms against CPython's 95), which matches AWFY's stated
"peak performance" intent. It is fair if applied to every language and every benchmark, and if
the write-up says Ruby needs 30 iterations to get there. It would hide the warm-up cost that
scripts pay.

**Flag: fair as a labeled variant, not as a default to recommend.** `--yjit-call-threshold=1`
or `--zjit-call-threshold=1` compiles everything on first call, including one-time setup code.
ZJIT at threshold 1 compiles with no profile, so its code is worse in general. In real apps
these settings cost memory and compile time; neither JIT's docs suggest them outside tests.
Report "Ruby, JIT threshold 1" as a tuned config next to the defaults, never in place of them.

**JIT feature: this is the real fix, and part of it already exists as a prototype.** Two levels:

1. Count back edges toward the call threshold (Kokubun's c19). Mandelbrot's first call runs
   millions of back edges, so `mandelbrot` would compile on call 2: 11 of our 12 iterations
   compiled.
2. Enter compiled code at a loop header (OSR). Only this helps a method that is called once,
   like k-nucleotide's `count_frequencies`, a script's main loop, or a migration that walks a
   table in one `while`.

**Who is affected.** Long-running servers almost never: request-path methods are called
thousands of times and cross 30 (or 120) calls in seconds. Idiomatic loops are mostly safe too:
`each`, `map`, `times` and friends call a block, and the block is its own ISEQ that compiles
after 30 iterations (k-nucleotide's blocks at lines 79, 80 and 95 all compile). What stays in
the interpreter is a `while` or `until` loop whose method is called fewer than 30 times:
numeric kernels, parsers, simulations, benchmark-style scripts, one-shot jobs and CLI tools
written with explicit loops.

## 6. The k-nucleotide port

`benchmarksgame/variants/knucleotide-ruby-py3port.rb`, 5M-nucleotide input, one worker
(`onecpu.rb` forces `Etc.nprocessors` to 1 so the counting runs in the measured process).
`count_frequencies` is called once per worker; its main loop (lines 91 to 96) is a `while`.

- Default flags: neither JIT compiles `count_frequencies`; both compile the blocks inside it.
- YJIT threshold 1 compiles it. ZJIT threshold 1 compiles it with no profile; it then side
  exits (293 `no_profile_send`, 59 `no_profile_getivar` in the run) and finishes the call in
  the interpreter. ZJIT with threshold 2 never compiles it (one call).

Cycles (`kn-cycles.txt`): interpreter 46.5 B, YJIT 38.4 B, YJIT threshold 1 33.9 B (12% fewer),
ZJIT 37.2 B, ZJIT threshold 1 37.8 B (no change).

Wall clock, median of 5 rounds (`time_knuc.txt`; load average rose from 18.5 to 29.0 on 10
cores during the run, so spreads are 5 to 10%): interpreter 14.59 s, YJIT 11.43 s, YJIT
threshold 1 9.96 s (13% faster than default YJIT), ZJIT 11.66 s, ZJIT threshold 1 11.65 s.

So threshold 1 is no fix for ZJIT here. Only entering JIT code mid-call would help.

## Files

- `time_mandelbrot.py`, `time_mandelbrot.json`: the wall-clock run above.
- `time_knuc.sh`, `time_knuc.txt`, `onecpu.rb`: the k-nucleotide run.
- `cycles.txt`, `kn-cycles.txt`: instructions and cycles from `/usr/bin/time -l` (Mandelbrot
  lines are 30 and 60 iterations).
- `ISSUE-DRAFT.md`: the upstream issue text. Not posted.

## The back-edge commit, timed (December 23, 2026)

`k0kubun/ruby` `zjit-headline20` was fetched into `src/ruby-upstream-2026-12-22`
(`refs/remotes/k0kubun/zjit-headline20`, tip d048c1f24, December 18). 98b8881e73 is no longer on
it: the branch was rebased, and "ZJIT: Compile and recompile back-edge-hot ISEQs promptly" is now
9f3de1e72 (4th from the tip; `JIT_BACKEDGE` in `insns.def`, `vm_exec.h`, `zjit.c`, 79 lines). Not
compared with 98b8881e73's diff, which isn't fetchable here. Built `-O3` with the configure line
of `ruby-master-fresh`: `opt/ruby-k0-backedge` (9f3de1e72) and `opt/ruby-k0-backedge-parent`
(54eb3804c), worktrees `src/ruby-k0-backedge*`.

`research/patch-bench/time_backedge.rb`: 5 rounds, each after the quiet gate (1-minute load 1.7
to 2.4 at the starts), builds rotated per round; `--zjit`; AWFY Mandelbrot 12 iterations at
inner 220 (per-iteration times), then the k-nucleotide port on one worker (`onecpu.rb`, 5M input,
whole process). Output `research/patch-bench/out/time-backedge.md`.

| Mandelbrot ms | it 1 | 2 | 3 | 4..12 |
|---|---:|---:|---:|---:|
| master 8b26712bad | 167.6 | 169.0 | 167.2 | 167 to 168.5 |
| parent 54eb3804c | 171.8 | 169.2 | 169.1 | 166.7 to 168.7 |
| back-edge 9f3de1e72 | 163.5 | 167.4 | 76.5 | 75.0 to 76.8 |

k-nucleotide: 10.15 s master, 10.28 s parent, 10.09 s back-edge (medians; per-run spread about
0.5 s), so no change. The commit makes Mandelbrot compile on its 3rd call (the back-edge samples
in calls 1 and 2 count toward the threshold), sooner than `--zjit-call-threshold=1` did on
master 3732ab9a9f (80 ms from iteration 6). It does nothing for a loop in a method called once, as expected
of a commit without OSR. Filled into `patches/ruby/7-zjit-loop-warmup.issue.md`.
