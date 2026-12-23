import sys, time; sys.path.insert(0, "/Users/irinanazarova/Projects/ruby-vs-python-bench/web/python")
import workloads
r = workloads.Router(); res=[x[1] for x in r.routes]; paths=r.paths
for _ in range(3):
  t0=time.perf_counter()
  for _ in range(5):
    for p in paths:
      for re_ in res: re_.fullmatch(p)
  print("fullmatch", (time.perf_counter()-t0)*200, "ms/pass")
