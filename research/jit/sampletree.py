"""Parse macOS `sample` call graphs. Usage:
  python3 sampletree.py FILE incl [N]          inclusive share of the main thread per function
  python3 sampletree.py FILE callers FUNC      immediate callers of FUNC with counts
Shares are of the busiest thread's samples."""
import re, sys, collections
f, mode = sys.argv[1], sys.argv[2]
lines = open(f).read().split("Call graph:")[1].split("Total number in stack")[0].splitlines()
node = re.compile(r"^(?P<ind>[\s+!:|]*)(?P<n>\d+) (?P<name>.+?)(?:\s+\(in [^)]*\))?(?:\s+\+ .*)?$")
threads = []  # list of list of (depth, count, name)
for ln in lines:
    m = node.match(ln)
    if not m: continue
    depth = len(m.group("ind"))
    name = m.group("name").strip()
    name = re.sub(r"\s+\[0x.*$", "", name)
    if "Thread_" in name or name.startswith("Thread"):
        threads.append([]); 
    if threads: threads[-1].append((depth, int(m.group("n")), name))
main = max(threads, key=lambda t: t[0][1] if t else 0)
total = main[0][1]
stack = []
incl = collections.Counter(); callers = collections.Counter()
for depth, n, name in main:
    while stack and stack[-1][0] >= depth: stack.pop()
    names_above = {s[1] for s in stack}
    if name not in names_above: incl[name] += n
    if mode == "callers" and name == sys.argv[3] and stack:
        callers[stack[-1][1]] += n
    stack.append((depth, name))
if mode == "incl":
    k = int(sys.argv[3]) if len(sys.argv) > 3 else 40
    for name, n in incl.most_common(k): print(f"{100*n/total:5.1f}%  {name}")
    print("thread samples", total)
else:
    for name, n in callers.most_common(15): print(f"{100*n/total:5.1f}%  {name}")
