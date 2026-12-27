def __m(tag):
    import sys, gc
    d = {}
    for l in open("/proc/self/smaps_rollup"):
        if l.rstrip().endswith("kB"):
            d[l.split(":")[0]] = int(l.split()[1]) / 1024
    print(f"{tag:34s} rss={d['Rss']:6.1f} pss={d['Pss']:6.1f} uss={d['Private_Clean'] + d['Private_Dirty']:6.1f} anon={d['Anonymous']:6.1f} | blocks={sys.getallocatedblocks()} gc_objs={len(gc.get_objects())} modules={len(sys.modules)}")
