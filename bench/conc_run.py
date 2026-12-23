"""Concurrency sweep: throughput of each mode at 1..10 workers, per web workload.

Each worker builds its own workload and runs it PER times; wall clock covers all
workers. Three repetitions, shuffled order, median reported. Throughput is runs
per second across all workers; scaling is throughput over the same mode's
1-worker throughput.

Usage: python3 bench/conc_run.py [--out results/conc.json] [--workloads A,B]
"""
import json
import os
import random
import re
import statistics
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RUBY = os.path.join(ROOT, "opt", "ruby-master", "bin", "ruby")
PY = os.path.join(ROOT, "opt", "python-main", "bin", "python3")
PYFT = os.path.join(ROOT, "opt", "python-main-ft", "bin", "python3t")
RB_SCRIPT = os.path.join(ROOT, "concurrency", "conc.rb")
PY_SCRIPT = os.path.join(ROOT, "concurrency", "conc.py")

MODES = {
    "ruby threads (GVL)":        [RUBY, "--yjit", RB_SCRIPT, "threads"],
    "ruby ractors":              [RUBY, "--yjit", RB_SCRIPT, "ractors"],
    "ruby processes":            [RUBY, "--yjit", RB_SCRIPT, "processes"],
    "python threads (GIL)":      [PY, PY_SCRIPT, "threads"],
    "python threads (free-threaded)": [PYFT, PY_SCRIPT, "threads"],
    "python subinterpreters":    [PY, PY_SCRIPT, "subinterpreters"],
    "python processes":          [PY, PY_SCRIPT, "processes"],
}
WORKERS = [1, 2, 4, 6, 8, 10]
PER = {
    "JsonApi": 150, "HtmlRender": 600, "Router": 60, "RequestParse": 40, "OrmHydrate": 100,
    "ReportAggregate": 300, "TextProcessing": 20, "SessionSign": 40,
}
REPS = int(os.environ.get("REPS", 3))
WALL = re.compile(r"wall=([\d.]+) rps=([\d.]+)")


def main():
    args = sys.argv[1:]
    out = args[args.index("--out") + 1] if "--out" in args else os.path.join(ROOT, "results", "conc.json")
    names = args[args.index("--workloads") + 1].split(",") if "--workloads" in args else list(PER)
    results = {"meta": {"workers": WORKERS, "reps": REPS, "per": PER, "modes": list(MODES)}, "runs": {}}
    env = dict(os.environ, PYTHON_JIT="0")
    for name in names:
        results["runs"][name] = {m: {str(w): [] for w in WORKERS} for m in MODES}
        jobs = [(m, w) for m in MODES for w in WORKERS for _ in range(REPS)]
        random.shuffle(jobs)
        for mode, w in jobs:
            cmd = MODES[mode] + [name, str(w), str(PER[name])]
            p = subprocess.run(cmd, capture_output=True, text=True, env=env, timeout=900)
            m = WALL.search(p.stdout)
            entry = {"wall": float(m.group(1)), "rps": float(m.group(2))} if m and p.returncode == 0 \
                else {"error": (p.stdout + p.stderr)[-400:]}
            results["runs"][name][mode][str(w)].append(entry)
        for mode in MODES:
            row = []
            for w in WORKERS:
                ok = [e["rps"] for e in results["runs"][name][mode][str(w)] if "rps" in e]
                row.append(f"{statistics.median(ok):8.1f}" if ok else "     ERR")
            print(f"{name:16} {mode:32} rps@{WORKERS}: {' '.join(row)}", flush=True)
        with open(out, "w") as f:
            json.dump(results, f, indent=1)


if __name__ == "__main__":
    main()
