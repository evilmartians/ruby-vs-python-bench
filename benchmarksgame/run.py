"""The Benchmarks Game's fastest Ruby and Python program for each of its ten tests,
run on this project's interpreters at the site's input sizes.

Programs come from benchmarksgame-team.pages.debian.net (fastest/ruby-python3.html,
as listed on December 21, 2026). Each (test, config) runs REPS times in shuffled
order; the score is the best elapsed time, as on the site. CPU time is user+sys of
the run's processes. Every config's output must hash the same as the others'.
Python programs start through pyfork.py, which selects the fork start method
(Linux's default, which the site uses; macOS defaults to spawn).

Usage: python3 benchmarksgame/run.py [--only CONFIG,...] [--tests a,b] [--reps N] [--small]
Writes results/benchmarksgame.json.
"""
import hashlib
import json
import os
import random
import resource
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, "bench"))
from run import CONFIGS  # noqa: E402

# test, Ruby program, Python program, argument, stdin file
TESTS = [
    ("fannkuch-redux", "fannkuchredux-ruby-2", "fannkuchredux-python3-4", "12", None),
    ("n-body", "nbody-ruby-3", "nbody-python3-1", "50000000", None),
    ("spectral-norm", "spectralnorm-ruby-5", "spectralnorm-python3-4", "5500", None),
    ("mandelbrot", "mandelbrot-ruby-5", "mandelbrot-python3-7", "16000", None),
    ("fasta", "fasta-ruby-6", "fasta-python3-5", "25000000", None),
    ("k-nucleotide", "knucleotide-ruby-1", "knucleotide-python3-3", "0", "fasta25000000.txt"),
    ("reverse-complement", "revcomp-ruby-4", "revcomp-python3-5", "0", "fasta100000001.txt"),
    ("binary-trees", "binarytrees-ruby-5", "binarytrees-python3-4", "21", None),
    ("pidigits", "pidigits-ruby-1", "pidigits-python3-3", "10000", None),
    ("regex-redux", "regexredux-ruby-3", "regexredux-python3-2", "0", "fasta5000000.txt"),
]
SMALL = {"12": "10", "50000000": "500000", "5500": "500", "16000": "1000", "25000000": "250000",
         "21": "14", "10000": "1000"}


def arg(flag, default):
    return sys.argv[sys.argv.index(flag) + 1] if flag in sys.argv else default


def main():
    only = arg("--only", ",".join(CONFIGS)).split(",")
    tests = arg("--tests", ",".join(t[0] for t in TESTS)).split(",")
    reps = int(arg("--reps", "3"))
    small = "--small" in sys.argv
    out_path = os.path.join(ROOT, "results", "benchmarksgame-small.json" if small else "benchmarksgame.json")
    results = {"meta": {"reps": reps, "small": small, "started": time.ctime(), "configs": only}, "runs": {}}
    for name, rprog, pprog, n, stdin in TESTS:
        if name not in tests:
            continue
        if small:
            n, stdin = SMALL.get(n, n), ("fasta5000000.txt" if stdin else None)
        runs = results["runs"][name] = {c: [] for c in only}
        for _ in range(reps):
            order = only[:]
            random.shuffle(order)
            for config in order:
                c = CONFIGS[config]
                if c["lang"] == "ruby":
                    cmd = c["cmd"] + ["-W0", os.path.join(HERE, "programs", rprog + ".rb"), n]
                else:
                    cmd = c["cmd"] + ["-OO", os.path.join(HERE, "pyfork.py"), os.path.join(HERE, "programs", pprog + ".py"), n]
                env = dict(os.environ, **c.get("env", {}))
                if c["lang"] == "python":
                    # pidigits and regex-redux load GMP and PCRE2 through ctypes. Without
                    # this, macOS finds no GMP and its own older PCRE2 in /usr/lib.
                    env["DYLD_FALLBACK_LIBRARY_PATH"] = "/opt/homebrew/lib"
                before = resource.getrusage(resource.RUSAGE_CHILDREN)
                t0 = time.perf_counter()
                with open(os.path.join(HERE, "input", stdin), "rb") if stdin else open(os.devnull, "rb") as fin:
                    p = subprocess.run(cmd, stdin=fin, capture_output=True, env=env, timeout=3600)
                elapsed = time.perf_counter() - t0
                after = resource.getrusage(resource.RUSAGE_CHILDREN)
                cpu = after.ru_utime - before.ru_utime + after.ru_stime - before.ru_stime
                entry = {"elapsed": round(elapsed, 3), "cpu": round(cpu, 3), "md5": hashlib.md5(p.stdout).hexdigest()}
                if p.returncode != 0:
                    entry["error"] = p.stderr.decode(errors="replace")[-400:]
                runs[config].append(entry)
        hashes = {e["md5"] for es in runs.values() for e in es if "error" not in e}
        line = []
        for config in only:
            ok = [e for e in runs[config] if "error" not in e]
            line.append(f"{config}={min(e['elapsed'] for e in ok):.2f}s" if ok else f"{config}=ERR")
        print(f"{name:19} {'outputs agree' if len(hashes) == 1 else 'OUTPUTS DIFFER'}  " + " ".join(line), flush=True)
        with open(out_path, "w") as f:
            json.dump(results, f, indent=1)


if __name__ == "__main__":
    main()
