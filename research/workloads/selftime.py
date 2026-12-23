import re, sys, collections
lines = open(sys.argv[1]).read().split("Call graph:")[1].split("Total number in stack")[0].splitlines()
pat = re.compile(r'^([\s+!:|]*?)(\d+)\s+(.*?)\s+\(in ([^)]+)\)')
nodes = []
for l in lines:
    m = pat.match(l)
    if not m: continue
    depth = len(m.group(1)); nodes.append((depth, int(m.group(2)), m.group(3)+" ["+m.group(4)+"]"))
selfc = collections.Counter(); total = 0
for i,(d,c,n) in enumerate(nodes):
    child = 0
    for d2,c2,_ in nodes[i+1:]:
        if d2 <= d: break
        if child == 0 or True:
            pass
    # children = next nodes with depth > d until depth<=d, but only immediate ones
    j = i+1; cd = None
    while j < len(nodes) and nodes[j][0] > d:
        if cd is None: cd = nodes[j][0]
        if nodes[j][0] == cd: child += nodes[j][1]
        j += 1
    selfc[n] += c - child
total = sum(selfc.values())
for n,c in selfc.most_common(int(sys.argv[2]) if len(sys.argv)>2 else 30):
    print(f"{100*c/total:5.1f}%  {n}")
