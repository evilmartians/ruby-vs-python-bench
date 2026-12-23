"""Count tokens for equivalent Ruby and Python programs.

Three corpora, each paired program by program:
  awfy     - Are We Fast Yet: 14 benchmarks ported line for line (same design in every language)
  web      - our 8 web workloads (web/ruby/workloads.rb vs web/python/workloads.py)
  rosetta  - Rosetta Code tasks solved in both languages (idiomatic, many authors);
             first listed solution per language

"code" strips comment-only lines and blank lines, so license headers and
explanations don't count. Reports the total ratio (Ruby / Python) and the
median per-pair ratio. Usage: tokens/.venv/bin/python tokens/count.py [--json out.json]
"""
import json
import os
import re
import statistics
import sys

import tiktoken

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENCODINGS = ["o200k_base", "cl100k_base"]


def code_only(text, lang):
    out = []
    in_block = False
    for line in text.splitlines():
        s = line.strip()
        if lang == "ruby":
            if s.startswith("=begin"):
                in_block = True
            if in_block:
                if s.startswith("=end"):
                    in_block = False
                continue
        if not s or s.startswith("#"):
            continue
        out.append(line)
    return "\n".join(out)


def read(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


def awfy_pairs():
    base = os.path.join(ROOT, "src", "awfy", "benchmarks")
    names = ["bounce", "cd", "deltablue", "havlak", "json", "list", "mandelbrot", "nbody",
             "permute", "queens", "richards", "sieve", "storage", "towers"]
    for n in names:
        yield n, read(os.path.join(base, "Ruby", f"{n}.rb")), read(os.path.join(base, "Python", f"{n}.py"))


def web_pairs():
    rb = read(os.path.join(ROOT, "web", "ruby", "workloads.rb"))
    py = read(os.path.join(ROOT, "web", "python", "workloads.py"))
    yield "workloads", rb, py


def first_solution(folder, ext):
    files = sorted(f for f in os.listdir(folder) if f.endswith(ext))
    if not files:
        return None
    # Rosetta names solutions task-1.rb, task-2.rb ...; prefer the "-1" or unnumbered one.
    files.sort(key=lambda f: (0 if re.search(r"-1\.\w+$", f) or not re.search(r"-\d+\.\w+$", f) else 1, f))
    return read(os.path.join(folder, files[0]))


def rosetta_pairs():
    base = os.path.join(ROOT, "src", "rosetta", "Task")
    for task in sorted(os.listdir(base)):
        rdir, pdir = os.path.join(base, task, "Ruby"), os.path.join(base, task, "Python")
        if not (os.path.isdir(rdir) and os.path.isdir(pdir)):
            continue
        rb, py = first_solution(rdir, ".rb"), first_solution(pdir, ".py")
        if rb and py:
            yield task, rb, py


def measure(pairs, enc):
    rows = []
    for name, rb, py in pairs:
        r_raw, p_raw = len(enc.encode(rb, disallowed_special=())), len(enc.encode(py, disallowed_special=()))
        rc, pc = code_only(rb, "ruby"), code_only(py, "python")
        r_code, p_code = len(enc.encode(rc, disallowed_special=())), len(enc.encode(pc, disallowed_special=()))
        if p_code == 0 or r_code == 0:
            continue
        rows.append({"name": name, "ruby_raw": r_raw, "python_raw": p_raw,
                     "ruby_code": r_code, "python_code": p_code,
                     "ruby_chars": len(rc), "python_chars": len(pc)})
    return rows


def summarize(rows):
    rt, pt = sum(r["ruby_code"] for r in rows), sum(r["python_code"] for r in rows)
    ratios = [r["ruby_code"] / r["python_code"] for r in rows]
    return {
        "pairs": len(rows),
        "ruby_tokens": rt, "python_tokens": pt, "total_ratio": rt / pt,
        "ruby_raw": sum(r["ruby_raw"] for r in rows), "python_raw": sum(r["python_raw"] for r in rows),
        "median_ratio": statistics.median(ratios),
        "ruby_fewer_share": sum(1 for x in ratios if x < 1) / len(ratios),
    }


def main():
    out = {}
    corpora = {"awfy": awfy_pairs, "web": web_pairs, "rosetta": rosetta_pairs}
    for enc_name in ENCODINGS:
        enc = tiktoken.get_encoding(enc_name)
        for corpus, pairs in corpora.items():
            rows = measure(pairs(), enc)
            s = summarize(rows)
            out[f"{corpus}/{enc_name}"] = {"summary": s, "rows": rows}
            print(f"{corpus:8} {enc_name:12} pairs={s['pairs']:5} ruby={s['ruby_tokens']:8} "
                  f"python={s['python_tokens']:8} total_ratio={s['total_ratio']:.3f} "
                  f"median_ratio={s['median_ratio']:.3f} ruby_fewer_in={s['ruby_fewer_share']:.0%}")
    if "--json" in sys.argv:
        with open(sys.argv[sys.argv.index("--json") + 1], "w") as f:
            json.dump(out, f, indent=1)


if __name__ == "__main__":
    main()
