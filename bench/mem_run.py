"""Memory of each concurrency mode: peak footprint of every process the run starts.

Runs the same commands as bench/conc_run.py with MEMREPORT=1, which makes every
process (the parent, and each forked worker) print its own lifetime peak footprint
(macOS rusage_info_v4.ri_lifetime_max_phys_footprint) as it finishes. The score is
their sum. Footprint is the number Activity Monitor's Memory column shows: it counts
the pages a process has written to, so pages a forked worker still shares with its
parent are charged to the parent only. Each worker builds its own copy of the data
in every mode. PER is conc_run's, scaled up so each run lasts a few seconds.

Usage: python3 bench/mem_run.py [--workloads A,B] [--workers 1,4,10] [--modes "ruby ractors,..."] [--out results/mem.json]
Env: SCALE (default 15) multiplies conc_run's PER; REPS (default 3), the median is kept.
"""
import json
import os
import re
import statistics
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from conc_run import MODES, PER, ROOT  # noqa: E402

SCALE = int(os.environ.get("SCALE", 15))
REPS = int(os.environ.get("REPS", 3))
PEAK = re.compile(r"mem_peak pid=(\d+) bytes=(\d+)")


def measure(cmd, env):
    p = subprocess.run(cmd, capture_output=True, text=True, env=env)
    peaks = [int(b) for _, b in PEAK.findall(p.stdout)]
    m = re.search(r"wall=([\d.]+)", p.stdout)
    return {"peak_mb": round(sum(peaks) / 2**20, 1), "procs": len(peaks),
            "per_proc_mb": [round(b / 2**20, 1) for b in peaks],
            "wall": float(m.group(1)) if m else None, "ok": p.returncode == 0 and bool(peaks)}


def main():
    args = sys.argv[1:]
    opt = lambda f, d: args[args.index(f) + 1] if f in args else d  # noqa: E731
    names = opt("--workloads", ",".join(PER)).split(",")
    workers = [int(w) for w in opt("--workers", "1,4,10").split(",")]
    out = opt("--out", os.path.join(ROOT, "results", "mem.json"))
    modes = opt("--modes", ",".join(MODES)).split(",")
    env = dict(os.environ, PYTHON_JIT="0", MEMREPORT="1")
    results = {"meta": {"scale": SCALE, "reps": REPS, "workers": workers,
                        "per": {n: PER[n] * SCALE for n in names}}, "runs": {}}
    for name in names:
        results["runs"][name] = {}
        for mode in modes:
            base = MODES[mode]
            row = {}
            for w in workers:
                row[str(w)] = [measure(base + [name, str(w), str(PER[name] * SCALE)], env) for _ in range(REPS)]
            results["runs"][name][mode] = row
            cells = []
            for w in workers:
                ok = [r["peak_mb"] for r in row[str(w)] if r["ok"]]
                cells.append(f"{statistics.median(ok):8.1f}" if len(ok) == REPS else "     ERR")
            print(f"{name:16} {mode:32} peak MB @{workers}: {' '.join(cells)}", flush=True)
        with open(out, "w") as f:
            json.dump(results, f, indent=1)


if __name__ == "__main__":
    main()
