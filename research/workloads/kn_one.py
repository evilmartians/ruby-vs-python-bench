import sys, time, runpy
g = runpy.run_path("/Users/irinanazarova/Projects/ruby-vs-python-bench/benchmarksgame/programs/knucleotide-python3-3.py", run_name="x")
tr = bytes.maketrans(b'GTCAgtca', b'\x00\x01\x02\x03\x00\x01\x02\x03')
with open(sys.argv[1], "rb") as f: seq = g["read_sequence"](f, b'THREE', tr)
def bits(t):
    b = 0
    for c in t.encode('latin1').translate(tr): b = b*4 + c
    return b
mono=('G','A','T','C'); di=tuple(a+b for a in mono for b in mono); ks=('GGT','GGTA','GGTATT','GGTATTTTAATT','GGTATTTTAATTTATAGT')
rf=[(1,tuple(map(bits,mono))),(2,tuple(map(bits,di)))]+[(len(s),(bits(s),)) for s in ks]
n=len(seq)//10; t0=time.perf_counter(); g["count_frequencies"](seq, rf, n, 2*n); print("one partition (%d bytes): %.2f s" % (n, time.perf_counter()-t0))
