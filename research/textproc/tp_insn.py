"""TextProcessing stage by stage, instructions retired per full run. Deterministic estimate."""
import sys, os, html
here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, "..", "..", "web", "python")]
import insn, workloads
tp = workloads.TextProcessing()
bodies = [p["body"] for p in tp.posts]; titles = [p["title"] for p in tp.posts]
esc = [html.escape(b) for b in bodies]
lines = [l for e in esc for l in e.split("\n")]
ins = [l[3:] if l.startswith("## ") else l[2:] if l.startswith("# ") else l for l in lines]
B, C, L, S, T = tp.BOLD, tp.CODE, tp.LINK, tp.SLUG, tp.TAG
b1 = [B.sub(r"<strong>\1</strong>", l) for l in ins]
b2 = [C.sub(r"<code>\1</code>", l) for l in b1]
htmls = [tp.markdown(b) for b in bodies]
down = [t.lower() for t in titles]
dashed = [S.sub("-", s) for s in down]
def each(seq, f):
    def g():
        for x in seq: f(x)
    return g
rows = [
  ("escape", each(bodies, html.escape)),
  ("split lines", each(esc, lambda e: e.split("\n"))),
  ("line dispatch", each(lines, lambda l: l[3:] if l.startswith("## ") else l[2:] if l.startswith("# ") else l)),
  ("gsub bold", each(ins, lambda l: B.sub(r"<strong>\1</strong>", l))),
  ("gsub code", each(b1, lambda l: C.sub(r"<code>\1</code>", l))),
  ("gsub link", each(b2, lambda l: L.sub(r'<a href="\2">\1</a>', l))),
  ("inline total", each(ins, tp.inline)),
  ("markdown", each(bodies, tp.markdown)),
  ("slug downcase", each(titles, str.lower)),
  ("slug gsub", each(down, lambda s: S.sub("-", s))),
  ("slug trim", each(dashed, lambda s: s.strip("-"))),
  ("slugify", each(titles, tp.slugify)),
  ("word split", each(bodies, lambda b: len(b.split()))),
  ("tag strip", each(htmls, lambda h: T.sub("", h))),
  ("excerpt", each(htmls, lambda h: tp.excerpt(h, 140))),
  ("run", tp.run),
]
for k, f in rows:
    print(f"{k:<14} {insn.per(f, 20):12d}")
