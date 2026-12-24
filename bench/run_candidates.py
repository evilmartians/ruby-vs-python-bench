"""Candidate configs for the December 22, 2026 measurement round.

A copy of bench/run.py's method (INVOCATIONS fresh processes x ITERATIONS iterations,
score = median of the second half of every invocation, config order shuffled per
benchmark and invocation), with extra configs: new Ruby builds, runtime flags, Ruby
code variants loaded with -r (workloads.rb and workloads.py were revised for idiom on
December 23, 2026, and Router moved to route objects on December 24: rounds before
idiomatic-web-1 ran the earlier code, and Router rounds before router-find-1 ran `index`
over pairs), their Python counterparts, and alternative implementations. bench/run.py is left as it was.

A config may restrict itself to some benchmarks ("benches") or suites ("suites"), and
may replace the harness script or working directory per suite ("script", "cwd").

Usage: python3 bench/run_candidates.py [suite[:Bench,...] ...] --only CONFIG,... --round NAME
Each round is merged into results/candidates-2026-12-22.json under rounds[NAME].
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
V = os.path.join(ROOT, "web", "ruby", "variants")
PC = os.path.join(ROOT, "research", "python_counterparts")


def rb(prefix):
    return os.path.join(OPT, prefix, "bin", "ruby")


RUBY = rb("ruby-master")            # master 3732ab9a9f, -O3 (the published config)
FRESH = rb("ruby-master-fresh")     # master 8b26712bad, -O3
PGO = rb("ruby-master-pgo")         # 8b26712bad, PGO + ThinLTO
LTO = rb("ruby-master-lto")         # 8b26712bad, ThinLTO
JEM = rb("ruby-master-pgo-jemalloc")
M2 = rb("ruby-master-pgo-m2")
BIGDIV = rb("ruby-master-bigdiv")
NOGMP = os.path.join(ROOT, "research", "jit", "build", "prefix-nogmp", "bin", "ruby")
ZFIX = os.path.join(ROOT, "research", "jit", "build", "zjitfix-ruby")
PRELUDE = os.path.join(ROOT, "research", "jit", "jit_prelude.rb")
RUBY405 = "/opt/homebrew/opt/ruby/bin/ruby"
PY = os.path.join(OPT, "python-main", "bin", "python3")
PYFT = os.path.join(OPT, "python-main-ft", "bin", "python3t")
PYTC = os.path.join(OPT, "python-main-tc", "bin", "python3")
PROP = rb("ruby-master-proposed")              # 8b26712bad + array-cmp + iterators + ZJIT fix (not merged)
PROPPGO = rb("ruby-master-proposed-pgo")
CORE = rb("ruby-master-proposed-core")         # merge-ready subset: array-cmp, count/sum, ZJIT fix
COREPGO = rb("ruby-master-proposed-core-pgo")
GSUB = rb("ruby-master-textproc-gsub")         # 8b26712bad + gsub patch (not merged)
GSUBPGO = rb("ruby-master-textproc-gsub-pgo")
GMPCONV = rb("ruby-master-gmpconv")
P1 = rb("ruby-master-p1-arycmp")              # -O3, 8b26712bad + patch 1 only
P12 = rb("ruby-master-count-always")          # -O3, + patch 1, count-only patch 2, patch 3            # 8b26712bad + bignum GMP limb copy (not merged)
PYPY = os.path.join(OPT, "pypy3.12-v8.1.1-macos_arm64", "bin", "pypy3")
GRAALPY = os.path.join(OPT, "graalpy3.13-25.6.5.1-macos-aarch64", "bin", "graalpy")
JEMALLOC = "/opt/homebrew/opt/jemalloc/lib/libjemalloc.2.dylib"
INL = ["--zjit-inline-threshold=200"]
ALLFAIR = ["-r", os.path.join(V, "all_fair.rb")]
AWFY_SR = os.path.join(OPT, "awfy-somrandom")
SS = os.path.join(ROOT, "research", "sessionsign")
OSSLFIX = ["-I", os.path.join(SS, "openssl-gem", "lib"), "-I", os.path.join(SS, "build", "patched")]
OSSLBASE = ["-I", os.path.join(SS, "openssl-gem-master", "lib"), "-I", os.path.join(SS, "build", "base")]


def variant(name):
    return ["-r", os.path.join(V, name + ".rb")]


def ruby(cmd, **kw):
    return dict(lang="ruby", cmd=cmd, **kw)


def python(cmd, jit=None, **kw):
    env = dict(kw.pop("env", {}))
    if jit is not None:
        env["PYTHON_JIT"] = "1" if jit else "0"
    return dict(lang="python", cmd=cmd, env=env, **kw)


CONFIGS = {
    # Published baselines (same interpreters as results/web.json)
    "ruby-4.1dev":            ruby([RUBY]),
    "ruby-4.1dev-yjit":       ruby([RUBY, "--yjit"]),
    "ruby-4.1dev-zjit":       ruby([RUBY, "--zjit"]),
    "ruby-4.0.5-yjit":        ruby([RUBY405, "--yjit"]),
    "python-3.16a":           python([PY], jit=False),
    "python-3.16a-jit":       python([PY], jit=True),
    "python-3.16a-ft":        python([PYFT]),
    "python-3.16a-mimalloc":  python([PY], jit=False, env={"PYTHONMALLOC": "mimalloc"}),
    "python-3.16a-jit-mimalloc": python([PY], jit=True, env={"PYTHONMALLOC": "mimalloc"}),
    "python-tc":              python([PYTC], jit=False),
    "python-tc-mimalloc":     python([PYTC], jit=False, env={"PYTHONMALLOC": "mimalloc"}),
    "python-tc-jit":          python([PYTC], jit=True),
    # Builds (8b26712bad)
    "fresh":                  ruby([FRESH]),
    "fresh-yjit":             ruby([FRESH, "--yjit"]),
    "fresh-zjit":             ruby([FRESH, "--zjit"]),
    "lto-yjit":               ruby([LTO, "--yjit"]),
    "lto-zjit":               ruby([LTO, "--zjit"]),
    "pgo":                    ruby([PGO]),
    "pgo-yjit":               ruby([PGO, "--yjit"]),
    "pgo-zjit":               ruby([PGO, "--zjit"]),
    "pgo-jemalloc-yjit":      ruby([JEM, "--yjit"]),
    "pgo-jemalloc-zjit":      ruby([JEM, "--zjit"]),
    "pgo-m2-zjit":            ruby([M2, "--zjit"]),
    "pgo-m2-yjit":            ruby([M2, "--yjit"]),
    "python-3.16a-jemalloc":  python([PY], jit=False, env={"PYTHONMALLOC": "malloc", "DYLD_INSERT_LIBRARIES": JEMALLOC}),
    # Runtime flags on the published build
    "zjit-inline200":         ruby([RUBY, "--zjit"] + INL),
    "zjit-inline200-unb":     ruby([RUBY, "--zjit"] + INL + ["--zjit-inline-budget=0"]),
    "yjit-thr1":              ruby([RUBY, "--yjit", "--yjit-call-threshold=1"]),
    "zjit-thr1":              ruby([RUBY, "--zjit", "--zjit-call-threshold=1"]),
    "pgo-yjit-thr1":          ruby([PGO, "--yjit", "--yjit-call-threshold=1"]),
    "pgo-zjit-thr1":          ruby([PGO, "--zjit", "--zjit-call-threshold=1"]),
    "pgo-zjit-inline200":     ruby([PGO, "--zjit"] + INL),
    # Proposed upstream patches, each against its own unpatched build (label "proposed patch")
    "proposed-zjit":          ruby([PROP, "--zjit"]),
    "proposed-yjit":          ruby([PROP, "--yjit"]),
    "proposed-pgo-zjit":      ruby([PROPPGO, "--zjit"]),
    "proposed-pgo-yjit":      ruby([PROPPGO, "--yjit"]),
    "allfair-proposed-pgo-zjit": ruby([PROPPGO, "--zjit"] + ALLFAIR),
    "core-zjit":              ruby([CORE, "--zjit"]),
    "core-pgo-zjit":          ruby([COREPGO, "--zjit"]),
    "core-pgo-yjit":          ruby([COREPGO, "--yjit"]),
    "allfair-core-pgo-zjit":  ruby([COREPGO, "--zjit"] + ALLFAIR),
    "gsub-yjit":              ruby([GSUB, "--yjit"]),
    "gsub-pgo-yjit":          ruby([GSUBPGO, "--yjit"]),
    "gsub-pgo-zjit":          ruby([GSUBPGO, "--zjit"]),
    "allfair-gsub-pgo-yjit":  ruby([GSUBPGO, "--yjit"] + ALLFAIR),
    "allfair-gsub-pgo-zjit":  ruby([GSUBPGO, "--zjit"] + ALLFAIR),
    "osslfix-pgo-yjit":       ruby([PGO, "--yjit"] + OSSLFIX, benches={"SessionSign"}),
    "osslfix-pgo-zjit":       ruby([PGO, "--zjit"] + OSSLFIX, benches={"SessionSign"}),
    "osslbase-pgo-yjit":      ruby([PGO, "--yjit"] + OSSLBASE, benches={"SessionSign"}),
    "py-hmac-digest":         python([PY], jit=False, script={"web": os.path.join(PC, "session_sign_hmac_digest.py")}, benches={"SessionSign"}),
    "py-hmac-digest-jit":     python([PY], jit=True, script={"web": os.path.join(PC, "session_sign_hmac_digest.py")}, benches={"SessionSign"}),
    "py-hmac-digest-mimalloc": python([PY], jit=False, env={"PYTHONMALLOC": "mimalloc"}, script={"web": os.path.join(PC, "session_sign_hmac_digest.py")}, benches={"SessionSign"}),
    "gmpconv-yjit":           ruby([GMPCONV, "--yjit"]),
    # Patched master (older projection: prelude monkeypatch, superseded by proposed-*)
    "zjitfix-zjit":           ruby([ZFIX, "--zjit"]),
    "zjitfix-yjit":           ruby([ZFIX, "--yjit"]),
    "zjitfix-prelude-inl":    ruby([ZFIX, "--zjit"] + INL + ["-r", PRELUDE]),
    # Fair code variants (one per workload, see web/ruby/variants/all_fair.rb)
    "allfair-yjit":           ruby([RUBY, "--yjit"] + ALLFAIR),
    "allfair-zjit":           ruby([RUBY, "--zjit"] + ALLFAIR),
    "allfair-pgo-yjit":       ruby([PGO, "--yjit"] + ALLFAIR),
    "allfair-pgo-zjit":       ruby([PGO, "--zjit"] + ALLFAIR),
    "allfair-pgo-zjit-inl":   ruby([PGO, "--zjit"] + INL + ALLFAIR),
    "allfair-zjitfix-prelude-inl": ruby([ZFIX, "--zjit"] + INL + ["-r", PRELUDE] + ALLFAIR),
    "allfair-zjitfix-zjit":   ruby([ZFIX, "--zjit"] + ALLFAIR),
    # Router written as a match method that returns at the first hit (one match per route),
    # the reviewer's alternative in research/idiomatic/REVIEW.md; published Router uses match?.
    "router1match-pgo-zjit":  ruby([PGO, "--zjit", "-r", os.path.join(ROOT, "research", "idiomatic", "ruby", "router_single_match.rb")], benches={"Router"}),
    "router1match-pgo-yjit":  ruby([PGO, "--yjit", "-r", os.path.join(ROOT, "research", "idiomatic", "ruby", "router_single_match.rb")], benches={"Router"}),
    "routermatchp-zjit":      ruby([RUBY, "--zjit"] + variant("router_match_p"), benches={"Router"}),
    # Borderline variants, each with its Python counterpart
    "hmac-template-yjit":     ruby([RUBY, "--yjit"] + variant("session_sign_hmac_template"), benches={"SessionSign"}),
    "hmac-template-zjit":     ruby([RUBY, "--zjit"] + variant("session_sign_hmac_template"), benches={"SessionSign"}),
    "hmac-template-pgo-yjit": ruby([PGO, "--yjit"] + variant("session_sign_hmac_template"), benches={"SessionSign"}),
    "hmac-template-pgo-zjit": ruby([PGO, "--zjit"] + variant("session_sign_hmac_template"), benches={"SessionSign"}),
    "py-hmac-copy":           python([PY], jit=False, script={"web": os.path.join(PC, "session_sign_hmac_copy.py")}, benches={"SessionSign"}),
    "py-hmac-copy-jit":       python([PY], jit=True, script={"web": os.path.join(PC, "session_sign_hmac_copy.py")}, benches={"SessionSign"}),
    "topn-zjit":              ruby([RUBY, "--zjit"] + variant("report_aggregate_topn"), benches={"ReportAggregate"}),
    "topn-yjit":              ruby([RUBY, "--yjit"] + variant("report_aggregate_topn"), benches={"ReportAggregate"}),
    "topn-pgo-zjit":          ruby([PGO, "--zjit"] + variant("report_aggregate_topn"), benches={"ReportAggregate"}),
    "topn-zjitfix-prelude-inl": ruby([ZFIX, "--zjit"] + INL + ["-r", PRELUDE] + variant("report_aggregate_topn"), benches={"ReportAggregate"}),
    "py-nsmallest":           python([PY], jit=False, script={"web": os.path.join(PC, "report_aggregate_nsmallest.py")}, benches={"ReportAggregate"}),
    "py-nsmallest-jit":       python([PY], jit=True, script={"web": os.path.join(PC, "report_aggregate_nsmallest.py")}, benches={"ReportAggregate"}),
    "data-zjit":              ruby([RUBY, "--zjit"] + variant("report_aggregate_data"), benches={"ReportAggregate"}),
    "data-yjit":              ruby([RUBY, "--yjit"] + variant("report_aggregate_data"), benches={"ReportAggregate"}),
    "data-pgo-zjit":          ruby([PGO, "--zjit"] + variant("report_aggregate_data"), benches={"ReportAggregate"}),
    "data-pgo-yjit":          ruby([PGO, "--yjit"] + variant("report_aggregate_data"), benches={"ReportAggregate"}),
    "data-proposed-pgo-zjit": ruby([PROPPGO, "--zjit"] + variant("report_aggregate_data"), benches={"ReportAggregate"}),
    "data-core-pgo-zjit":     ruby([COREPGO, "--zjit"] + variant("report_aggregate_data"), benches={"ReportAggregate"}),
    "topn-proposed-pgo-zjit": ruby([PROPPGO, "--zjit"] + variant("report_aggregate_topn"), benches={"ReportAggregate"}),
    "topn-core-pgo-zjit":     ruby([COREPGO, "--zjit"] + variant("report_aggregate_topn"), benches={"ReportAggregate"}),
    "py-dataclass-mimalloc":  python([PY], jit=False, env={"PYTHONMALLOC": "mimalloc"}, script={"web": os.path.join(PC, "report_aggregate_dataclass.py")}, benches={"ReportAggregate"}),
    "py-dataclass-tc":        python([PYTC], jit=False, script={"web": os.path.join(PC, "report_aggregate_dataclass.py")}, benches={"ReportAggregate"}),
    "py-dataclass":           python([PY], jit=False, script={"web": os.path.join(PC, "report_aggregate_dataclass.py")}, benches={"ReportAggregate"}),
    "py-dataclass-jit":       python([PY], jit=True, script={"web": os.path.join(PC, "report_aggregate_dataclass.py")}, benches={"ReportAggregate"}),
    # Patches 1 and 2 as now proposed (count only, sum held back), -O3 builds, ReportAggregate
    "p1-zjit":                ruby([P1, "--zjit"], benches={"ReportAggregate"}),
    "p12-zjit":               ruby([P12, "--zjit"], benches={"ReportAggregate"}),
    "topn-fresh-zjit":        ruby([FRESH, "--zjit"] + variant("report_aggregate_topn"), benches={"ReportAggregate"}),
    "topn-p1-zjit":           ruby([P1, "--zjit"] + variant("report_aggregate_topn"), benches={"ReportAggregate"}),
    "topn-p12-zjit":          ruby([P12, "--zjit"] + variant("report_aggregate_topn"), benches={"ReportAggregate"}),
    "data-fresh-zjit":        ruby([FRESH, "--zjit"] + variant("report_aggregate_data"), benches={"ReportAggregate"}),
    "data-p1-zjit":           ruby([P1, "--zjit"] + variant("report_aggregate_data"), benches={"ReportAggregate"}),
    "data-p12-zjit":          ruby([P12, "--zjit"] + variant("report_aggregate_data"), benches={"ReportAggregate"}),
    "trs-zjit":               ruby([RUBY, "--zjit"] + variant("text_processing_tr_s"), benches={"TextProcessing"}),
    "trs-yjit":               ruby([RUBY, "--yjit"] + variant("text_processing_tr_s"), benches={"TextProcessing"}),
    "trs-pgo-yjit":           ruby([PGO, "--yjit"] + variant("text_processing_tr_s"), benches={"TextProcessing"}),
    # Alternative implementations (own rows; fair counterparts are PyPy and GraalPy)
    "spinel-web":             ruby([os.path.join(OPT, "spinel-web.sh")], suites={"web"}),
    "spinel-web-O3":          ruby([os.path.join(OPT, "spinel-web-O3.sh")], suites={"web"}),
    "spinel-awfy":            ruby([os.path.join(OPT, "spinel-awfy.sh")], suites={"awfy"}),
    "monoruby":               ruby([os.path.join(OPT, "src-alt", "monoruby", "target", "release", "monoruby")]),
    "truffleruby-native":     ruby([os.path.join(OPT, "truffleruby-40.1.1-macos-aarch64", "bin", "ruby"), "-rerb"]),
    "truffleruby-jvm":        ruby([os.path.join(OPT, "truffleruby-jvm-40.1.1-macos-aarch64", "bin", "ruby"), "-rerb"]),
    "jruby-10.1":             ruby(["/opt/homebrew/bin/jruby", "-rerb"]),
    "zruby":                  ruby([os.path.join(OPT, "zruby-fast", "bin", "zruby"), "-rerb"],
                                   script={"awfy": os.path.join(AWFY_SR, "harness.rb")}, cwd={"awfy": AWFY_SR},
                                   skip={"RequestParse"}),
    "pypy-3.12":              python([PYPY]),
    "graalpy-native":         python([GRAALPY]),
}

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
EXPECTED_WEB = {
    "JsonApi": "26697224", "HtmlRender": "46331", "Router": "3339975284",
    "RequestParse": "3910933858", "OrmHydrate": "934668398", "ReportAggregate": "855153012",
    "TextProcessing": "123286811", "SessionSign": "3114018251",
}

ITERATIONS = int(os.environ.get("ITERATIONS", 12))
INVOCATIONS = int(os.environ.get("INVOCATIONS", 3))
LINE = re.compile(r"runtime: (\d+)us")
RSS = re.compile(r"(\d+)\s+maximum resident set size")
OUT = os.path.join(ROOT, "results", "candidates-2026-12-22.json")


def applies(config, suite, bench):
    c = CONFIGS[config]
    if "suites" in c and suite not in c["suites"]:
        return False
    if "benches" in c and bench not in c["benches"]:
        return False
    return bench not in c.get("skip", ())


def command(suite, config, bench, inner, iterations):
    c = CONFIGS[config]
    if suite == "awfy":
        d = os.path.join(ROOT, "src", "awfy", "benchmarks", "Ruby" if c["lang"] == "ruby" else "Python")
    else:
        d = os.path.join(ROOT, "web", c["lang"])
    script = os.path.join(d, "harness.rb" if c["lang"] == "ruby" else "harness.py")
    script = c.get("script", {}).get(suite, script)
    d = c.get("cwd", {}).get(suite, d)
    return d, ["/usr/bin/time", "-l"] + c["cmd"] + [script, bench, str(iterations), str(inner)]


def run_once(suite, config, bench, inner, iterations):
    cwd, cmd = command(suite, config, bench, inner, iterations)
    env = dict(os.environ, **CONFIGS[config].get("env", {}))
    try:
        p = subprocess.run(cmd, cwd=cwd, env=env, capture_output=True, text=True, timeout=1800)
    except subprocess.TimeoutExpired:
        return {"error": "timeout"}
    times = [int(t) for t in LINE.findall(p.stdout)]
    rss = RSS.search(p.stderr)
    if p.returncode != 0 or len(times) != iterations:
        return {"error": (p.stdout + p.stderr)[-600:]}
    checksum = re.search(r"checksum=(\d+)", p.stdout)
    return {"times_us": times, "rss_bytes": int(rss.group(1)) if rss else None,
            "checksum": checksum.group(1) if checksum else None}


def main():
    args = sys.argv[1:]
    opts = {}
    for flag in ("--only", "--round", "--out"):
        if flag in args:
            i = args.index(flag)
            opts[flag] = args[i + 1]
            del args[i:i + 2]
    only = opts["--only"].split(",")
    for c in only:
        assert c in CONFIGS, c
    round_name = opts.get("--round", time.strftime("%H%M"))
    out = opts.get("--out", OUT)
    iterations = ITERATIONS
    suites = args or ["web"]
    data = json.load(open(out)) if os.path.exists(out) else {"rounds": {}}
    rnd = data["rounds"][round_name] = {
        "meta": {"iterations": iterations, "invocations": INVOCATIONS, "started": time.ctime(),
                 "uptime": subprocess.run(["uptime"], capture_output=True, text=True).stdout.strip(),
                 "configs": {k: {kk: (sorted(vv) if isinstance(vv, set) else vv) for kk, vv in CONFIGS[k].items()}
                             for k in only}},
        "runs": {}, "summary": {}}
    for spec in suites:
        suite, _, pick = spec.partition(":")
        for bench, inner in SUITES[suite].items():
            if pick and bench not in pick.split(","):
                continue
            if os.environ.get("CHECK"):
                inner = 1
            key = f"{suite}/{bench}"
            cfgs = [c for c in only if applies(c, suite, bench)]
            rnd["runs"][key] = {c: [] for c in cfgs}
            for _ in range(INVOCATIONS):
                order = cfgs[:]
                random.shuffle(order)
                for config in order:
                    rnd["runs"][key][config].append(run_once(suite, config, bench, inner, iterations))
            line, summ = [], {}
            for config in cfgs:
                invs = [r for r in rnd["runs"][key][config] if "times_us" in r]
                if len(invs) < INVOCATIONS:
                    line.append(f"{config}=ERR")
                    summ[config] = None
                    continue
                sums = {r["checksum"] for r in invs}
                bad = suite == "web" and sums != {EXPECTED_WEB[bench]}
                steady = [t for r in invs for t in r["times_us"][iterations // 2:]]
                ms = statistics.median(steady) / 1000
                summ[config] = {"ms": round(ms, 2), "checksum_ok": not bad,
                                "warmup_first_ms": round(statistics.median(r["times_us"][0] for r in invs) / 1000, 1),
                                "rss_mb": round(max(r["rss_bytes"] or 0 for r in invs) / 2**20, 1)}
                line.append(f"{config}={ms:.1f}ms{' BADSUM' if bad else ''}")
            rnd["summary"][key] = summ
            print(key, " ".join(line), flush=True)
            rnd["meta"]["finished"] = time.ctime()
            with open(out, "w") as f:
                json.dump(data, f, indent=1)


if __name__ == "__main__":
    main()
