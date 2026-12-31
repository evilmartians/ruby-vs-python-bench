"""Tables for the December 31, 2026 Fly run: Ruby 4.1.0 against Python 3.15.3. Usage: python3 summarize.py"""
import json, math, os, statistics
H = os.path.dirname(os.path.abspath(__file__))
w = json.load(open(os.path.join(H, "fly-web-awfy.json")))
it = w["meta"]["iterations"]
def score(invs):
    ok = [r for r in invs if "times_us" in r]
    return statistics.median([t for r in ok for t in r["times_us"][it // 2:]]) / 1000 if len(ok) == len(invs) else None
def rss(invs):
    return max(r["rss_bytes"] for r in invs if r.get("rss_bytes")) / 2**20
def best(d, keys, f):
    v = {k: f(d[k]) for k in keys if k in d}
    k = min(v, key=v.get); return k, v[k]
RO3 = ["ruby-4.1.0-yjit", "ruby-4.1.0-zjit"]; RPGO = ["ruby-4.1.0-pgo-yjit", "ruby-4.1.0-pgo-zjit"]
PY = ["python-3.15.3", "python-3.15.3-jit", "python-3.15.3-ft", "python-3.15.3-tc"]
short = lambda k: k.replace("ruby-4.1.0-", "").replace("python-3.15.3-", "").replace("python-3.15.3", "pgo-lto")
for suite in ("web", "awfy"):
    print(f"\n{suite}: ms, Ruby best of YJIT/ZJIT, Python best of 4 builds; ratio > 1 means Ruby faster")
    print("| Benchmark | Ruby -O3 | Ruby PGO | Python (build) | -O3 ratio | PGO ratio | peak RSS Ruby PGO / Python MB |")
    print("|---|---|---|---|---|---|---|")
    g1, g2 = [], []
    for key, d in w["runs"].items():
        if not key.startswith(suite): continue
        k1, a = best(d, RO3, score); k2, b = best(d, RPGO, score); kp, p = best(d, PY, score)
        g1.append(p / a); g2.append(p / b)
        print(f"| {key.split('/')[1]} | {a:.0f} ({short(k1)}) | {b:.0f} ({short(k2)}) | {p:.0f} ({short(kp)}) | {p/a:.2f}x | {p/b:.2f}x | {rss(d[k2]):.0f} / {rss(d[kp]):.0f} |")
    gm = lambda xs: math.exp(sum(map(math.log, xs)) / len(xs))
    print(f"| geomean | | | | {gm(g1):.2f}x | {gm(g2):.2f}x | |")
b = json.load(open(os.path.join(H, "fly-benchmarksgame.json")))
print("\nBenchmarks Game: best elapsed of 3, seconds; ratio > 1 means Ruby faster")
print("| Test | Ruby -O3 | Ruby PGO | Python (build) | -O3 ratio | PGO ratio |\n|---|---|---|---|---|---|")
el = lambda es: min(e["elapsed"] for e in es if "error" not in e)
for t, d in b["runs"].items():
    k1, a = best(d, RO3, el); k2, c = best(d, RPGO, el); kp, p = best(d, PY, el)
    print(f"| {t} | {a:.2f} ({short(k1)}) | {c:.2f} ({short(k2)}) | {p:.2f} ({short(kp)}) | {p/a:.2f}x | {p/c:.2f}x |")
