import sys, os, html, re
here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, "..", "..", "web", "python")]
import insn, workloads
tp = workloads.TextProcessing()
esc = [html.escape(p["body"]) for p in tp.posts]
lines = [l for e in esc for l in e.split("\n")]
ins = [l[3:] if l.startswith("## ") else l[2:] if l.startswith("# ") else l for l in lines]
htmls = [tp.markdown(p["body"]) for p in tp.posts]
hit = [l for l in ins if "**" in l]; miss = [l for l in ins if "**" not in l]
B, T = tp.BOLD, tp.TAG
print("lines", len(ins), "with a bold", len(hit), "TAG matches", sum(len(T.findall(h)) for h in htmls))
def each(seq, f):
    def g():
        for x in seq: f(x)
    return g
rows = [
  ("bold search all", each(ins, B.search)),
  ("bold sub static all", each(ins, lambda l: B.sub("<strong>x</strong>", l))),
  ("bold sub tmpl all", each(ins, lambda l: B.sub(r"<strong>\1</strong>", l))),
  ("bold sub func all", each(ins, lambda l: B.sub(lambda m: f"<strong>{m[1]}</strong>", l))),
  ("bold sub count=1 all", each(ins, lambda l: B.sub(r"<strong>\1</strong>", l, count=1))),
  ("bold sub tmpl miss", each(miss, lambda l: B.sub(r"<strong>\1</strong>", l))),
  ("bold sub tmpl hit", each(hit, lambda l: B.sub(r"<strong>\1</strong>", l))),
  ("tag finditer", each(htmls, lambda h: [m for m in T.finditer(h)])),
  ("tag sub ''", each(htmls, lambda h: T.sub("", h))),
  ("tag findall", each(htmls, T.findall)),
  ("tag split", each(htmls, T.split)),
]
for k, f in rows:
    print(f"{k:<22} {insn.per(f, 20):12d}")
