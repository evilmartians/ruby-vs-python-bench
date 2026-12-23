"""Is SessionSign's in-process scaling limit OpenSSL? Usage:
  python sign_probe.py MODE VARIANT WORKERS PER   (MODE: threads | subinterpreters | processes)
VARIANT: full (SessionSign as benchmarked, hmac on OpenSSL), full-sha2 (same, with an HMAC built
on _sha2, HACL*, which doesn't link OpenSSL), hmac-openssl and hmac-sha2 (only the two HMACs
per session, no JSON or Base64). Run threads on the free-threaded build."""
import multiprocessing
import os
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
WEB = os.path.join(HERE, "..", "web", "python")


def setup():
    for p in (WEB, HERE):
        if p not in sys.path:
            sys.path.insert(0, p)


def work(variant, per):
    setup()
    import hashlib
    import hmac
    import _sha2
    import workloads
    key = workloads.SessionSign.SECRET.ljust(64, b"\0")
    ipad = bytes(b ^ 0x36 for b in key)
    opad = bytes(b ^ 0x5C for b in key)

    def sha2_hmac(data):
        return _sha2.sha256(opad + _sha2.sha256(ipad + data).digest()).hexdigest()

    assert sha2_hmac(b"x") == hmac.new(workloads.SessionSign.SECRET, b"x", hashlib.sha256).hexdigest()

    class Sha2Sign(workloads.SessionSign):
        def sign(self, data):
            return sha2_hmac(data.encode())

    if variant in ("full", "full-sha2"):
        b = (workloads.SessionSign if variant == "full" else Sha2Sign)()
        for _ in range(per):
            b.run()
    elif variant in ("hmac-openssl", "hmac-sha2"):
        datas = [f"eyJ1c2VyX2lkIjo{i}xMjM0NSwiY3NyZiI6ImFiY2RlZiJ9".encode() for i in range(500)]
        secret = workloads.SessionSign.SECRET
        for _ in range(per):
            for d in datas:
                for _ in range(2):
                    if variant == "hmac-openssl":
                        hmac.new(secret, d, hashlib.sha256).hexdigest()
                    else:
                        sha2_hmac(d)
    else:
        raise SystemExit("unknown variant")
    return per


def main():
    setup()
    mode, variant, workers, per = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
    t0 = time.perf_counter()
    if mode == "threads":
        ts = [threading.Thread(target=work, args=(variant, per)) for _ in range(workers)]
        [t.start() for t in ts]
        [t.join() for t in ts]
    elif mode == "subinterpreters":
        from concurrent.futures import InterpreterPoolExecutor
        import sign_probe
        with InterpreterPoolExecutor(max_workers=workers) as pool:
            [f.result() for f in [pool.submit(sign_probe.work, variant, per) for _ in range(workers)]]
    elif mode == "processes":
        ctx = multiprocessing.get_context("fork")
        ps = [ctx.Process(target=work, args=(variant, per)) for _ in range(workers)]
        [p.start() for p in ps]
        [p.join() for p in ps]
    else:
        raise SystemExit("unknown mode")
    print(f"rps={workers * per / (time.perf_counter() - t0):.1f}")


if __name__ == "__main__":
    main()
