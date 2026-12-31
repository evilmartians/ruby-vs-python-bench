"""Run AWFY and the web workloads across Ruby and Python configurations.

Each (benchmark, config) pair runs in INVOCATIONS fresh processes of ITERATIONS
iterations each. The score is the median iteration time over the second half of
every invocation (steady state, after JIT warm-up); warm-up is reported too.
Peak memory is the process's maximum resident set size (/usr/bin/time -l).
Config order is shuffled per benchmark and invocation, so drift in machine
state spreads evenly across configs.

Usage: python3 bench/run.py [suite[:Bench,...] ...] [--only CONFIG,...] [--out results/run.json]
"""
import json
import os
import random
import re
import statistics
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OPT = os.path.join(ROOT, "opt")
RUBY = os.path.join(OPT, "ruby-master", "bin", "ruby")
PY = os.path.join(OPT, "python-main", "bin", "python3")
PYFT = os.path.join(OPT, "python-main-ft", "bin", "python3t")

CONFIGS = {
    "ruby-4.1dev":        {"lang": "ruby", "cmd": [RUBY]},
    "ruby-4.1dev-yjit":   {"lang": "ruby", "cmd": [RUBY, "--yjit"]},
    "ruby-4.1dev-zjit":   {"lang": "ruby", "cmd": [RUBY, "--zjit"]},
    "python-3.16a":       {"lang": "python", "cmd": [PY], "env": {"PYTHON_JIT": "0"}},
    "python-3.16a-jit":   {"lang": "python", "cmd": [PY], "env": {"PYTHON_JIT": "1"}},
    "python-3.16a-ft":    {"lang": "python", "cmd": [PYFT]},
    "ruby-4.0.5-yjit":    {"lang": "ruby", "cmd": ["/opt/homebrew/opt/ruby/bin/ruby", "--yjit"]},
    "python-3.14.5":      {"lang": "python", "cmd": ["/opt/homebrew/bin/python3"]},
}
if os.environ.get("BENCH_CONFIGS") == "fly":  # Ruby 4.1.0 against Python 3.15.3 on the Fly machine
    from fly_configs import CONFIGS  # noqa: E402,F811

# Inner sizes: a few hundred ms per iteration on the slowest config. AWFY's CD, Havlak,
# Mandelbrot and NBody verify only at fixed sizes, so those use the nearest valid one.
AWFY = {
    "Bounce": 300, "CD": 10, "DeltaBlue": 1000, "Havlak": 15, "Json": 40, "List": 400,
    "Mandelbrot": 220, "NBody": 40000, "Permute": 150, "Queens": 200, "Richards": 8,
    "Sieve": 600, "Storage": 200, "Towers": 150,
}
WEB = {
    "JsonApi": 200, "HtmlRender": 800, "Router": 100, "RequestParse": 60, "OrmHydrate": 150,
    "ReportAggregate": 400, "TextProcessing": 30, "SessionSign": 60,
}
SUITES = {"awfy": AWFY, "web": WEB}

ITERATIONS = int(os.environ.get("ITERATIONS", 12))
INVOCATIONS = int(os.environ.get("INVOCATIONS", 3))
LINE = re.compile(r"runtime: (\d+)us")
# /usr/bin/time: -l on macOS reports bytes, GNU time -v on Linux reports kilobytes
LINUX = sys.platform.startswith("linux")
TIME = ["/usr/bin/time", "-v" if LINUX else "-l"]
RSS = re.compile(r"Maximum resident set size \(kbytes\): (\d+)" if LINUX else r"(\d+)\s+maximum resident set size")
RSS_UNIT = 1024 if LINUX else 1


def command(suite, config, bench, inner):
    c = CONFIGS[config]
    if suite == "awfy":
        d = os.path.join(ROOT, "src", "awfy", "benchmarks", "Ruby" if c["lang"] == "ruby" else "Python")
        script = os.path.join(d, "harness.rb" if c["lang"] == "ruby" else "harness.py")
    else:
        d = os.path.join(ROOT, "web", c["lang"])
        script = os.path.join(d, "harness.rb" if c["lang"] == "ruby" else "harness.py")
    return d, TIME + c["cmd"] + [script, bench, str(ITERATIONS), str(inner)]


def run_once(suite, config, bench, inner):
    cwd, cmd = command(suite, config, bench, inner)
    env = dict(os.environ, **CONFIGS[config].get("env", {}))
    p = subprocess.run(cmd, cwd=cwd, env=env, capture_output=True, text=True, timeout=1800)
    times = [int(t) for t in LINE.findall(p.stdout)]
    rss = RSS.search(p.stderr)
    if p.returncode != 0 or len(times) != ITERATIONS:
        return {"error": (p.stdout + p.stderr)[-600:]}
    checksum = re.search(r"checksum=(\d+)", p.stdout)
    return {"times_us": times, "rss_bytes": int(rss.group(1)) * RSS_UNIT if rss else None,
            "checksum": checksum.group(1) if checksum else None}


def main():
    args = sys.argv[1:]
    out = os.path.join(ROOT, "results", "run.json")
    only = list(CONFIGS)
    if "--out" in args:
        out = args[args.index("--out") + 1]
        args = [a for i, a in enumerate(args) if a != "--out" and (i == 0 or args[i - 1] != "--out")]
    if "--only" in args:
        only = args[args.index("--only") + 1].split(",")
        args = [a for i, a in enumerate(args) if a != "--only" and (i == 0 or args[i - 1] != "--only")]
    suites = args or ["web", "awfy"]
    results = {"meta": {"iterations": ITERATIONS, "invocations": INVOCATIONS, "started": time.ctime(),
                        "configs": {k: CONFIGS[k] for k in only}}, "runs": {}}
    for spec in suites:  # "web" or "web:OrmHydrate,Router"
        suite, _, pick = spec.partition(":")
        for bench, inner in SUITES[suite].items():
            if pick and bench not in pick.split(","):
                continue
            key = f"{suite}/{bench}"
            results["runs"][key] = {c: [] for c in only}
            for _ in range(INVOCATIONS):
                order = only[:]
                random.shuffle(order)
                for config in order:
                    results["runs"][key][config].append(run_once(suite, config, bench, inner))
            line = []
            for config in only:
                invs = [r for r in results["runs"][key][config] if "times_us" in r]
                if len(invs) < INVOCATIONS:
                    line.append(f"{config}=ERR")
                    continue
                steady = [t for r in invs for t in r["times_us"][ITERATIONS // 2:]]
                line.append(f"{config}={statistics.median(steady) / 1000:.1f}ms")
            print(key, " ".join(line), flush=True)
            with open(out, "w") as f:
                json.dump(results, f, indent=1)


if __name__ == "__main__":
    main()
