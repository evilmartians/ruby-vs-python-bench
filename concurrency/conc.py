"""Usage: python conc.py MODE NAME WORKERS PER_WORKER
MODE: threads | subinterpreters | processes. Each worker builds its own workload
and runs it PER_WORKER times. Prints wall-clock seconds and runs per second.
Run threads on the default build (GIL) and the free-threaded build (python3.Xt)."""
import multiprocessing
import os
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
WEB = os.path.join(HERE, "..", "web", "python")
sys.path.insert(0, WEB)
import workloads  # noqa: E402


def work(name, per):
    bench = getattr(workloads, name)()
    for _ in range(per):
        bench.run()
    return per


def report_mem():
    """MEMREPORT=1 (macOS): print this process's lifetime peak footprint
    (rusage_info_v4.ri_lifetime_max_phys_footprint); bench/mem_run.py sums them."""
    if os.environ.get("MEMREPORT") != "1":
        return
    import ctypes
    import struct
    buf = ctypes.create_string_buffer(1024)
    ctypes.CDLL(None).proc_pid_rusage(os.getpid(), 4, buf)
    print(f"mem_peak pid={os.getpid()} bytes={struct.unpack_from('29Q', buf, 16)[28]}", flush=True)


def work_and_report(name, per):
    work(name, per)
    report_mem()


def add_path(path):
    sys.path.insert(0, path)
    sys.path.insert(0, HERE)


def main():
    mode, name = sys.argv[1], sys.argv[2]
    workers, per = int(sys.argv[3]), int(sys.argv[4])
    t0 = time.perf_counter()
    if mode == "threads":
        ts = [threading.Thread(target=work, args=(name, per)) for _ in range(workers)]
        for t in ts:
            t.start()
        for t in ts:
            t.join()
    elif mode == "subinterpreters":
        from concurrent.futures import InterpreterPoolExecutor
        import conc_worker
        with InterpreterPoolExecutor(max_workers=workers, initializer=add_path, initargs=(WEB,)) as pool:
            for f in [pool.submit(conc_worker.work, name, per) for _ in range(workers)]:
                f.result()
    elif mode == "processes":
        ctx = multiprocessing.get_context("fork")
        ps = [ctx.Process(target=work_and_report, args=(name, per)) for _ in range(workers)]
        for p in ps:
            p.start()
        for p in ps:
            p.join()
            if p.exitcode != 0:
                raise SystemExit("worker failed")
    else:
        raise SystemExit(f"unknown mode {mode}")
    wall = time.perf_counter() - t0
    report_mem()
    gil = getattr(sys, "_is_gil_enabled", lambda: True)()
    print(f"{mode}{'' if gil else '-ft'} {name} workers={workers} wall={wall:.4f} rps={workers * per / wall:.2f}")


if __name__ == "__main__":
    main()
