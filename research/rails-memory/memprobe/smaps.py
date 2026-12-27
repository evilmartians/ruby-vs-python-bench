# Usage: python3 smaps.py PID [label]. Classifies every VMA of /proc/PID/smaps and sums the fields (kB).
import sys, re, collections
pid = sys.argv[1]
F = ("Size", "Rss", "Pss", "Shared_Clean", "Shared_Dirty", "Private_Clean", "Private_Dirty", "Anonymous")
vmas = []
cur = None
for line in open(f"/proc/{pid}/smaps"):
    m = re.match(r"^([0-9a-f]+)-([0-9a-f]+) (\S+) \S+ \S+ \S+\s*(.*)$", line)
    if m:
        cur = dict(start=int(m[1], 16), end=int(m[2], 16), perms=m[3], path=m[4].strip())
        vmas.append(cur)
    else:
        k = line.split(":")[0]
        if k in F:
            cur[k] = int(line.split()[1])
ARENA = 64 << 20
cls = {}
# glibc non-main arenas: anon VMAs tiling a 64 MB aligned window, ending in a ---p reservation.
i = 0
while i < len(vmas):
    v = vmas[i]
    if v["path"] == "" and v["start"] % ARENA == 0 and "x" not in v["perms"]:
        j, end = i, v["start"]
        while j < len(vmas) and vmas[j]["start"] == end and vmas[j]["path"] == "" and "x" not in vmas[j]["perms"] and vmas[j]["end"] <= v["start"] + ARENA:
            end = vmas[j]["end"]; j += 1
        if end == v["start"] + ARENA and j - 1 > i and vmas[j - 1]["perms"] == "---p":
            for k in range(i, j): cls[k] = "anon: glibc thread arena (64MB heap)"
            i = j; continue
    i += 1
for i, v in enumerate(vmas):
    if i in cls: continue
    p, perms = v["path"], v["perms"]
    if p == "":
        prev = vmas[i - 1] if i else None
        if "x" in perms: c = "anon: executable (JIT code)"
        elif perms == "---p": c = "anon: ---p reservation/guard"
        elif prev and prev["path"] == "" and prev["perms"] == "---p" and prev["end"] == v["start"] and (prev["end"] - prev["start"]) <= 4096 * 16 and v["end"] - v["start"] >= (256 << 10):
            c = "anon: thread stack (after guard page)"
        else: c = "anon: other mmap (GC heap pages / malloc mmap / pymalloc arenas)"
    elif p == "[heap]": c = "[heap] (brk: main malloc arena)"
    elif p.startswith("[stack"): c = "[stack] main thread"
    elif p in ("[vvar]", "[vdso]", "[vsyscall]", "[vvar_vclock]"): c = "kernel vdso/vvar"
    elif re.search(r"/bin/ruby$", p): c = "file: ruby binary (static libruby)"
    elif re.search(r"/bin/python3[\d.]*$", p): c = "file: python binary (static libpython)"
    elif "/lib-dynload/" in p: c = "file: python stdlib C extensions"
    elif re.search(r"\.so", p) and ("/gems/" in p or "/lib/ruby/" in p): c = "file: ruby C extensions (gems + stdlib)"
    elif re.search(r"\.so", p) and "site-packages" in p: c = "file: python site-packages C extensions"
    elif re.search(r"\.sqlite3?(-shm|-wal)?$", p): c = "file: sqlite database (mmap)"
    elif "locale-archive" in p: c = "file: locale-archive"
    elif re.search(r"\.so", p): c = "file: system shared libs (" + ("libc/ld/libm" if re.search(r"/(libc|ld-linux|libm)[.-]", p) else "ssl/crypto" if re.search(r"lib(ssl|crypto)", p) else "other") + ")"
    elif p.startswith("/memfd:") or p.startswith("/dev/"): c = "special: " + p.split()[0]
    else: c = "file: other (" + p.split("/")[-1][:40] + ")"
    cls[i] = c
tot = collections.defaultdict(lambda: collections.Counter())
cnt = collections.Counter()
for i, v in enumerate(vmas):
    for k in F: tot[cls[i]][k] += v.get(k, 0)
    cnt[cls[i]] += 1
label = sys.argv[2] if len(sys.argv) > 2 else ""
print(f"## smaps pid {pid} {label}")
print(f"{'class':62s} {'n':>4s} {'SizeMB':>8s} {'RssMB':>7s} {'PssMB':>7s} {'PrivMB':>7s} {'ShrMB':>7s} {'AnonMB':>7s}")
grand = collections.Counter()
for c, t in sorted(tot.items(), key=lambda kv: -kv[1]["Rss"]):
    priv = t["Private_Clean"] + t["Private_Dirty"]; shr = t["Shared_Clean"] + t["Shared_Dirty"]
    print(f"{c:62s} {cnt[c]:4d} {t['Size']/1024:8.1f} {t['Rss']/1024:7.1f} {t['Pss']/1024:7.1f} {priv/1024:7.1f} {shr/1024:7.1f} {t['Anonymous']/1024:7.1f}")
    grand += t
priv = grand["Private_Clean"] + grand["Private_Dirty"]; shr = grand["Shared_Clean"] + grand["Shared_Dirty"]
print(f"{'TOTAL':62s} {len(vmas):4d} {grand['Size']/1024:8.1f} {grand['Rss']/1024:7.1f} {grand['Pss']/1024:7.1f} {priv/1024:7.1f} {shr/1024:7.1f} {grand['Anonymous']/1024:7.1f}")
if "-v" in sys.argv:
    for i, v in enumerate(vmas):
        if v.get("Rss", 0) >= 512:
            print(f"  {v['start']:x}-{v['end']:x} {v['perms']} size={(v['end']-v['start'])>>10}k rss={v.get('Rss',0)}k pss={v.get('Pss',0)}k anon={v.get('Anonymous',0)}k {cls[i]} {v['path'][-60:]}")
