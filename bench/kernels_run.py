"""Concurrency on four CPU kernels: Mandelbrot (float math), fannkuch (small integer
arrays), binary trees (allocation and GC), and k-mer counting over one shared
8M-character string (read-only shared data). Work is split into 48 tasks; worker w
runs tasks w, w+W, ... Each script times only its parallel section, and every
mode must return the same result.

Complements conc_run.py, where each worker builds its own web workload and nothing
is shared. Here the k-mer string is shared: Ruby makes it shareable for Ractors,
Python threads read it in place, and forked processes inherit it.

Usage: python3 bench/kernels_run.py [--reps N] [--workers 1,2,4,8] [--kernels a,b]
Writes results/kernels.json.
"""
import json
import os
import random
import statistics
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RUBY = os.path.join(ROOT, "opt", "ruby-master", "bin", "ruby")
PY = os.path.join(ROOT, "opt", "python-main", "bin", "python3")
PYFT = os.path.join(ROOT, "opt", "python-main-ft", "bin", "python3t")
RB = os.path.join(ROOT, "concurrency", "kernels.rb")
PYS = os.path.join(ROOT, "concurrency", "kernels.py")

MODES = {
    "ruby threads (GVL)": ([RUBY, "--yjit", RB], "threads"),
    "ruby ractors": ([RUBY, "--yjit", RB], "ractors"),
    "ruby processes": ([RUBY, "--yjit", RB], "processes"),
    "python threads (GIL)": ([PY, PYS], "threads"),
    "python threads (free-threaded)": ([PYFT, PYS], "threads"),
    "python processes": ([PY, PYS], "processes"),
}
SIZES = {"mandelbrot": "1600", "fannkuch": "10", "trees": "40", "kmers": "8000000"}


def arg(flag, default):
    return sys.argv[sys.argv.index(flag) + 1] if flag in sys.argv else default


def main():
    reps = int(arg("--reps", "3"))
    workers = [int(w) for w in arg("--workers", "1,2,4,8").split(",")]
    kernels = arg("--kernels", ",".join(SIZES)).split(",")
    out = os.path.join(ROOT, "results", "kernels.json")
    results = {"meta": {"reps": reps, "workers": workers, "sizes": SIZES, "modes": list(MODES)}, "runs": {}}
    env = dict(os.environ, PYTHON_JIT="0")
    for k in kernels:
        runs = results["runs"][k] = {m: {str(w): [] for w in workers} for m in MODES}
        jobs = [(m, w) for m in MODES for w in workers for _ in range(reps)]
        random.shuffle(jobs)
        answers = set()
        for mode, w in jobs:
            cmd, flag = MODES[mode]
            p = subprocess.run(cmd + [k, flag, str(w), SIZES[k]], capture_output=True, text=True, env=env, timeout=1800)
            f = p.stdout.split(" ", 4)
            if p.returncode == 0 and len(f) == 5:
                runs[mode][str(w)].append(float(f[3]))
                answers.add(f[4].strip().replace("(", "[").replace(")", "]").replace("'", '"'))
            else:
                runs[mode][str(w)].append({"error": (p.stdout + p.stderr)[-300:]})
        print(f"\n{k}  (results agree: {'yes' if len(answers) == 1 else 'NO'})")
        for mode in MODES:
            ok = {w: [t for t in runs[mode][str(w)] if isinstance(t, float)] for w in workers}
            one = statistics.median(ok[1]) if ok.get(1) else None
            cells = [f"{statistics.median(v):6.2f}s" + (f" {one / statistics.median(v):3.1f}x" if one else "") if v else "  ERR" for v in ok.values()]
            print(f"  {mode:32} " + "  ".join(cells), flush=True)
        with open(out, "w") as fo:
            json.dump(results, fo, indent=1)


if __name__ == "__main__":
    main()
