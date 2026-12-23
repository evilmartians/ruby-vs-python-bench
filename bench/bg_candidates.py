"""Benchmarks Game candidates for December 22, 2026, measured like benchmarksgame/run.py
(REPS runs per (test, entry) in shuffled order, best elapsed time, CPU = user+sys of the
children, every entry's output md5 must agree). Entries pair a config from
bench/run_candidates.py with a program, so a Ruby variant program can be timed next to
the site's fastest Ruby and Python programs. benchmarksgame/run.py is left as it was.

Usage: python3 bench/bg_candidates.py --tests pidigits,k-nucleotide [--reps 3] [--round NAME]
Merged into results/candidates-2026-12-22.json under rounds[NAME].
"""
import hashlib
import json
import os
import random
import resource
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from run_candidates import CONFIGS, OUT, ROOT  # noqa: E402

BG = os.path.join(ROOT, "benchmarksgame")
P = os.path.join(BG, "programs")
VAR = os.path.join(BG, "variants")
NOGMP_CFG = {"lang": "ruby", "cmd": [os.path.join(ROOT, "research", "jit", "build", "prefix-nogmp", "bin", "ruby"), "--yjit"]}
BIGDIV_CFG = {"lang": "ruby", "cmd": [os.path.join(ROOT, "opt", "ruby-master-bigdiv", "bin", "ruby"), "--yjit"]}
CONFIGS = dict(CONFIGS, **{"nogmp-yjit": NOGMP_CFG, "bigdiv-yjit": BIGDIV_CFG})

# test -> (arg, stdin, {entry: (config, program path)})
TESTS = {
    "pidigits": ("10000", None, {
        "ruby-4.1dev-yjit": ("ruby-4.1dev-yjit", os.path.join(P, "pidigits-ruby-1.rb")),
        "nogmp-yjit": ("nogmp-yjit", os.path.join(P, "pidigits-ruby-1.rb")),
        "bigdiv-yjit": ("bigdiv-yjit", os.path.join(P, "pidigits-ruby-1.rb")),
        "ruby-4.0.5-yjit": ("ruby-4.0.5-yjit", os.path.join(P, "pidigits-ruby-1.rb")),
        "pgo-yjit": ("pgo-yjit", os.path.join(P, "pidigits-ruby-1.rb")),
        "fresh-yjit": ("fresh-yjit", os.path.join(P, "pidigits-ruby-1.rb")),
        "gmpconv-yjit": ("gmpconv-yjit", os.path.join(P, "pidigits-ruby-1.rb")),
        "python-3.16a": ("python-3.16a", os.path.join(P, "pidigits-python3-3.py")),
    }),
    "k-nucleotide": ("0", "fasta25000000.txt", {
        "ruby#1-yjit": ("ruby-4.1dev-yjit", os.path.join(P, "knucleotide-ruby-1.rb")),
        "py3port-yjit": ("ruby-4.1dev-yjit", os.path.join(VAR, "knucleotide-ruby-py3port.rb")),
        "py3port-yjit-thr1": ("yjit-thr1", os.path.join(VAR, "knucleotide-ruby-py3port.rb")),
        "py3port-zjit-thr1": ("zjit-thr1", os.path.join(VAR, "knucleotide-ruby-py3port.rb")),
        "py3port-pgo-yjit-thr1": ("pgo-yjit-thr1", os.path.join(VAR, "knucleotide-ruby-py3port.rb")),
        "python-3.16a": ("python-3.16a", os.path.join(P, "knucleotide-python3-3.py")),
        "python-3.16a-jit": ("python-3.16a-jit", os.path.join(P, "knucleotide-python3-3.py")),
    }),
    "reverse-complement": ("0", "fasta100000001.txt", {
        "ruby#4-yjit": ("ruby-4.1dev-yjit", os.path.join(P, "revcomp-ruby-4.rb")),
        "bytesplice-yjit": ("ruby-4.1dev-yjit", os.path.join(VAR, "revcomp-ruby-bytesplice.rb")),
        "bytesplice-pgo-yjit": ("pgo-yjit", os.path.join(VAR, "revcomp-ruby-bytesplice.rb")),
        "python-3.16a": ("python-3.16a", os.path.join(P, "revcomp-python3-5.py")),
        "python-3.16a-jit": ("python-3.16a-jit", os.path.join(P, "revcomp-python3-5.py")),
    }),
}


def arg(flag, default):
    return sys.argv[sys.argv.index(flag) + 1] if flag in sys.argv else default


def main():
    tests = arg("--tests", ",".join(TESTS)).split(",")
    reps = int(arg("--reps", "3"))
    round_name = arg("--round", "bg")
    data = json.load(open(OUT)) if os.path.exists(OUT) else {"rounds": {}}
    rnd = data["rounds"][round_name] = {"meta": {"reps": reps, "started": time.ctime(),
                                                 "uptime": subprocess.run(["uptime"], capture_output=True, text=True).stdout.strip(),
                                                 "entries": {t: TESTS[t][2] for t in tests}},
                                        "runs": {}, "summary": {}}
    for name in tests:
        n, stdin, entries = TESTS[name]
        runs = rnd["runs"][name] = {e: [] for e in entries}
        for _ in range(reps):
            order = list(entries)
            random.shuffle(order)
            for e in order:
                config, prog = entries[e]
                c = CONFIGS[config]
                env = dict(os.environ, **c.get("env", {}))
                if c["lang"] == "ruby":
                    cmd = c["cmd"] + ["-W0", prog, n]
                else:
                    cmd = c["cmd"] + ["-OO", os.path.join(BG, "pyfork.py"), prog, n]
                    env["DYLD_FALLBACK_LIBRARY_PATH"] = "/opt/homebrew/lib"
                before = resource.getrusage(resource.RUSAGE_CHILDREN)
                t0 = time.perf_counter()
                with open(os.path.join(BG, "input", stdin), "rb") if stdin else open(os.devnull, "rb") as fin:
                    p = subprocess.run(cmd, stdin=fin, capture_output=True, env=env, timeout=3600)
                elapsed = time.perf_counter() - t0
                after = resource.getrusage(resource.RUSAGE_CHILDREN)
                cpu = after.ru_utime - before.ru_utime + after.ru_stime - before.ru_stime
                entry = {"elapsed": round(elapsed, 3), "cpu": round(cpu, 3), "md5": hashlib.md5(p.stdout).hexdigest()}
                if p.returncode != 0:
                    entry["error"] = p.stderr.decode(errors="replace")[-400:]
                runs[e].append(entry)
        hashes = {x["md5"] for xs in runs.values() for x in xs if "error" not in x}
        line, summ = [], {}
        for e in entries:
            ok = [x for x in runs[e] if "error" not in x]
            if ok:
                best = min(ok, key=lambda x: x["elapsed"])
                summ[e] = {"best_s": best["elapsed"], "cpu_s": best["cpu"]}
                line.append(f"{e}={best['elapsed']:.2f}s(cpu {best['cpu']:.0f})")
            else:
                summ[e] = None
                line.append(f"{e}=ERR")
        rnd["summary"][name] = dict(summ, outputs_agree=len(hashes) == 1, md5=sorted(hashes))
        print(f"{name:19} {'outputs agree' if len(hashes) == 1 else 'OUTPUTS DIFFER'}  " + " ".join(line), flush=True)
        rnd["meta"]["finished"] = time.ctime()
        with open(OUT, "w") as f:
            json.dump(data, f, indent=1)


if __name__ == "__main__":
    main()
