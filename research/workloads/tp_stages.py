import sys, time, html; sys.path.insert(0, "/Users/irinanazarova/Projects/ruby-vs-python-bench/web/python")
import workloads
tp = workloads.TextProcessing(); posts = tp.posts
bodies=[p["body"] for p in posts]; titles=[p["title"] for p in posts]
esc=[html.escape(b) for b in bodies]; lines=[l for e in esc for l in e.split("\n")]
htmls=[tp.markdown(b) for b in bodies]
def t(l, f, n=30):
    f(); t0=time.perf_counter()
    for _ in range(n): f()
    print(f"{l:22s} {(time.perf_counter()-t0)*1e6/n:8.1f} us")
B,C,L,T = tp.BOLD, tp.CODE, tp.LINK, tp.TAG
for _ in range(2):
    t("escape", lambda: [html.escape(b) for b in bodies])
    t("split lines", lambda: [e.split("\n") for e in esc])
    t("bold", lambda: [B.sub(r"<strong>\1</strong>", l) for l in lines])
    t("code", lambda: [C.sub(r"<code>\1</code>", l) for l in lines])
    t("link", lambda: [L.sub(r'<a href="\2">\1</a>', l) for l in lines])
    t("markdown total", lambda: [tp.markdown(b) for b in bodies])
    t("slugify", lambda: [tp.slugify(s) for s in titles])
    t("word split", lambda: [len(b.split()) for b in bodies])
    t("excerpt", lambda: [tp.excerpt(h, 140) for h in htmls])
    t("tag strip", lambda: [T.sub("", h) for h in htmls])
    t("run", tp.run)
    print()
