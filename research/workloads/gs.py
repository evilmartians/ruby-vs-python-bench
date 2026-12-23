import sys, time, html, re; sys.path.insert(0, "/Users/irinanazarova/Projects/ruby-vs-python-bench/web/python")
import workloads
tp = workloads.TextProcessing()
lines=[l for p in tp.posts for l in html.escape(p["body"]).split("\n")]
B=tp.BOLD
def t(l, f, n=40):
    f(); t0=time.perf_counter()
    for _ in range(n): f()
    print(f"{l:30s} {(time.perf_counter()-t0)*1e6/n:8.1f} us")
for _ in range(2):
    t("sub", lambda: [B.sub(r"<strong>\1</strong>", l) for l in lines])
    t("search only", lambda: [B.search(l) for l in lines])
    t("find('**')", lambda: [l.find("**") for l in lines])
    t("copy", lambda: [l + "" for l in lines])
