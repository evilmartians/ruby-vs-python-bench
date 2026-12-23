"""Usage: python harness.py NAME [iterations] [inner]
Same output format as web/python/harness.py, for the draft workloads in new_workloads.py."""
import sys
import time

import new_workloads

name = sys.argv[1]
iterations = int(sys.argv[2]) if len(sys.argv) > 2 else 10
inner = int(sys.argv[3]) if len(sys.argv) > 3 else 1
bench = getattr(new_workloads, name)()
result = None
for _ in range(iterations):
    t0 = time.perf_counter_ns()
    for _ in range(inner):
        result = bench.run()
    elapsed = time.perf_counter_ns() - t0
    print(f"{name}: iterations=1 runtime: {elapsed // 1000}us")
print(f"{name}: checksum={result}")
