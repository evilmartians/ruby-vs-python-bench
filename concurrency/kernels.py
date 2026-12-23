"""Parallel CPU workloads: python par.py WORKLOAD MODE WORKERS SIZE
MODE: threads | processes. Work is split into 48 tasks; worker w runs tasks w, w+W, ...
Prints: workload mode workers seconds result (seconds = parallel section only)."""
import sys, time, threading

T = 48

def mandel(size, t):
    n, count = size, 0
    for y in range(t, n, T):
        ci = 2.0 * y / n - 1.0
        for x in range(n):
            cr = 2.0 * x / n - 1.5
            zr = zi = 0.0
            for _ in range(50):
                tr = zr * zr - zi * zi + cr
                zi = 2.0 * zr * zi + ci
                zr = tr
                if zr * zr + zi * zi > 4.0:
                    break
            else:
                count += 1
    return count

def fact(n):
    f = 1
    for i in range(2, n + 1): f *= i
    return f

def fannkuch(n, t):
    total = fact(n); lo, hi = total * t // T, total * (t + 1) // T
    items, k, perm = list(range(n)), lo, []
    for i in range(n - 1, -1, -1):
        f = fact(i); perm.append(items.pop(k // f)); k %= f
    flips_sum = flips_max = 0
    for _ in range(hi - lo):
        p = perm[:]; flips = 0; first = p[0]
        while first:
            p[:first + 1] = p[first::-1]; flips += 1; first = p[0]
        flips_sum += flips
        if flips > flips_max: flips_max = flips
        i = n - 2
        while i >= 0 and perm[i] >= perm[i + 1]: i -= 1
        if i < 0: break
        j = n - 1
        while perm[j] <= perm[i]: j -= 1
        perm[i], perm[j] = perm[j], perm[i]
        perm[i + 1:] = perm[:i:-1]
    return (flips_sum, flips_max)

def bottom_up(d):
    return (bottom_up(d - 1), bottom_up(d - 1)) if d > 0 else (None, None)

def check(tree):
    l, r = tree
    return 1 if l is None else 1 + check(l) + check(r)

def trees(size, t):
    return sum(check(bottom_up(14)) for _ in range(size))

DNA = None
def make_dna(n):
    s, x = [], 42
    for _ in range(n):
        x = (x * 1103515245 + 12345) & 0x7fffffff
        s.append("ACGT"[(x >> 16) & 3])
    return "".join(s)

def kmers(size, t):
    s, n = DNA, len(DNA) - 5
    lo, hi = n * t // T, n * (t + 1) // T
    counts = {}
    for i in range(lo, hi):
        k = s[i:i + 6]
        counts[k] = counts.get(k, 0) + 1
    return counts

KERNELS = {"mandelbrot": mandel, "fannkuch": fannkuch, "trees": trees, "kmers": kmers}

def worker(args):
    name, size, w, W = args
    return [KERNELS[name](size, t) for t in range(w, T, W)]

def combine(name, parts):
    flat = [x for p in parts for x in p]
    if name == "fannkuch": return (sum(a for a, _ in flat), max(b for _, b in flat))
    if name == "kmers":
        out = {}
        for d in flat:
            for k, v in d.items(): out[k] = out.get(k, 0) + v
        return sorted(out.items())[:3] + [len(out)]
    return sum(flat)

if __name__ == "__main__":
    name, mode, W, size = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
    if name == "kmers": DNA = make_dna(size)
    jobs = [(name, size, w, W) for w in range(W)]
    t0 = time.perf_counter()
    if mode == "threads":
        parts = [None] * W
        def run(w): parts[w] = worker(jobs[w])
        ths = [threading.Thread(target=run, args=(w,)) for w in range(W)]
        for th in ths: th.start()
        for th in ths: th.join()
    else:
        import multiprocessing as mp
        with mp.get_context("fork").Pool(W) as pool: parts = pool.map(worker, jobs)
    el = time.perf_counter() - t0
    print(name, mode, W, f"{el:.3f}", combine(name, parts))
