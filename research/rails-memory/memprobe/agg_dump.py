# Aggregate ObjectSpace.dump_all JSON lines: memsize and count by type / imemo type / T_DATA struct.
import sys, json, collections
size = collections.Counter(); cnt = collections.Counter(); slot = collections.Counter()
for line in open(sys.argv[1]):
    try: o = json.loads(line)
    except Exception: continue
    t = o.get("type")
    if t is None or t == "ROOT": continue
    k = t
    if t == "IMEMO": k = "IMEMO/" + o.get("imemo_type", "?")
    elif t == "DATA": k = "DATA/" + str(o.get("struct", "?"))[:30]
    size[k] += o.get("memsize", 0); cnt[k] += 1; slot[k] += o.get("slot_size", 0)
tot = sum(size.values())
print(f"total memsize {tot/1048576:.1f} MB in {sum(cnt.values())} objects (slot bytes {sum(slot.values())/1048576:.1f} MB)")
for k, v in size.most_common(25):
    print(f"{k:40s} {v/1048576:7.2f} MB  n={cnt[k]:7d} slots={slot[k]/1048576:6.2f} MB")
