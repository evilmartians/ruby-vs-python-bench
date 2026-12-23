import hmac, hashlib, time
K=b"s3cr3t-key-base-for-the-benchmark-0123456789abcdef"; D="eyJ1c2VyX2lkIjo0MjQyLCJjc3JmIjoiMDAwMDAwMDAwMDAwMDAwMCIsImZsYXNoIjoicnVieSByYWlscyBmYXN0In0"
tm=hmac.new(K, digestmod=hashlib.sha256)
def t(l,f,n=20000):
    t0=time.perf_counter()
    for _ in range(n): f()
    print(f"{l:28s} {(time.perf_counter()-t0)*1e6/n:6.2f} us")
for _ in range(2):
    t("hmac.new(...).hexdigest", lambda: hmac.new(K, D.encode(), hashlib.sha256).hexdigest())
    t("tmpl.copy()", lambda: (lambda h: (h.update(D.encode()), h.hexdigest()))(tm.copy()))
    t("hmac.digest+hex", lambda: hmac.digest(K, D.encode(), "sha256").hex())
