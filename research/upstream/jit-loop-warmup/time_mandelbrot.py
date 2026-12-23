"""Wall-clock check: AWFY Mandelbrot (inner 220), 40 outer iterations per process.
Rounds interleave configs in shuffled order. Reports the median iteration time for
iterations 1-12 (what bench/run.py's 12-iteration runs see) and 31-40 (after the
default call threshold of 30 has compiled mandelbrot). Usage: python3 time_mandelbrot.py [rounds]"""
import json, os, random, re, statistics, subprocess, sys
ROOT = os.path.expanduser("~/Projects/ruby-vs-python-bench")
R = f"{ROOT}/opt/ruby-master-fresh/bin/ruby"
P = f"{ROOT}/opt/python-main/bin/python3"
AW = f"{ROOT}/src/awfy/benchmarks"
CONFIGS = {
    "ruby-interp": ([R], {}),
    "yjit": ([R, "--yjit"], {}),
    "yjit-t1": ([R, "--yjit", "--yjit-call-threshold=1"], {}),
    "zjit": ([R, "--zjit"], {}),
    "zjit-t1": ([R, "--zjit", "--zjit-call-threshold=1"], {}),
    "cpython": ([P], {"PYTHON_JIT": "0"}),
    "cpython-jit": ([P], {"PYTHON_JIT": "1"}),
}
N, INNER = 40, 220
rounds = int(sys.argv[1]) if len(sys.argv) > 1 else 5
out = {c: [] for c in CONFIGS}
print("load at start:", os.getloadavg())
for _ in range(rounds):
    order = list(CONFIGS); random.shuffle(order)
    for c in order:
        cmd, env = CONFIGS[c]
        lang = "Python" if "cpython" in c else "Ruby"
        script = "harness.py" if lang == "Python" else "harness.rb"
        p = subprocess.run(cmd + [script, "Mandelbrot", str(N), str(INNER)], cwd=f"{AW}/{lang}",
                           env=dict(os.environ, **env), capture_output=True, text=True)
        t = [int(x) / 1000 for x in re.findall(r"runtime: (\d+)us", p.stdout)]
        assert len(t) == N, (c, p.stdout[-300:], p.stderr[-300:])
        out[c].append(t)
print("load at end:", os.getloadavg())
for c, runs in out.items():
    early = statistics.median([x for r in runs for x in r[:12]])
    late = statistics.median([x for r in runs for x in r[30:]])
    print(f"{c:12s} iters 1-12: {early:7.1f} ms   iters 31-40: {late:7.1f} ms   (per-run late medians: {[round(statistics.median(r[30:]),1) for r in runs]})")
json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "time_mandelbrot.json"), "w"))
