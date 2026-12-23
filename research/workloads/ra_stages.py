import sys, time; sys.path.insert(0, "/Users/irinanazarova/Projects/ruby-vs-python-bench/web/python")
import workloads
from collections import defaultdict
orders = workloads.ReportAggregate().orders
paid = [o for o in orders if o["status"] == "paid"]
bc = defaultdict(int)
for o in paid: bc[o["customer_id"]] += o["total_cents"]
def t(l, f, n=400):
    f(); t0 = time.perf_counter()
    for _ in range(n): f()
    print(f"{l:22s} {(time.perf_counter()-t0)*1e6/n:7.1f} us")
def by_c():
    h = defaultdict(int)
    for o in paid: h[o["customer_id"]] += o["total_cents"]
def grp():
    g = defaultdict(list)
    for o in paid: g[o["month"]].append(o)
for _ in range(3):
    t("select", lambda: [o for o in orders if o["status"] == "paid"])
    t("by_customer", by_c)
    t("sort", lambda: sorted(bc.items(), key=lambda kv: (-kv[1], kv[0]))[:20])
    t("group loop", grp)
    t("sums", lambda: (sum(o["total_cents"] for o in paid), sum(o["items"] for o in paid)))
    t("count", lambda: sum(1 for o in orders if o["status"] == "refunded"))
    print()
