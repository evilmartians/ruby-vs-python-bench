# gunicorn -c this file (via GUNICORN_CMD_ARGS). Inert until SIGURG; mode from /data/fw/memprobe/ctl.
import os, sys, gc, signal, ctypes, threading

DIR = "/data/fw/memprobe/out"
libc = ctypes.CDLL(None)

def _status():
    with open("/proc/self/status") as f:
        return " | ".join(l.strip() for l in f if l.split(":")[0] in ("VmRSS", "RssAnon", "RssFile", "RssShmem", "VmData", "Threads"))

def _to_file(path, fn):
    sys.stderr.flush()
    save = os.dup(2)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o644)
    os.dup2(fd, 2)
    try:
        fn()
    finally:
        sys.stderr.flush()
        libc.fflush(None)
        os.dup2(save, 2); os.close(save); os.close(fd)

def _stats(base):
    import types, tracemalloc
    with open(base + ".txt", "w") as io:
        p = lambda *a: print(*a, file=io)
        p("pid", os.getpid(), sys.version)
        p("status_before", _status())
        p("allocated_blocks", sys.getallocatedblocks())
        p("gc_count", gc.get_count(), "gc_stats", gc.get_stats())
        objs = gc.get_objects()
        p("gc_tracked_objects", len(objs))
        from collections import Counter
        c = Counter(type(o).__name__ for o in objs)
        p("top_types", c.most_common(20))
        funcs = [o for o in objs if isinstance(o, types.FunctionType)]
        codes = {id(f.__code__): f.__code__ for f in funcs}
        p("functions", len(funcs), "code_objects_reachable", len(codes), "code_getsizeof_sum", sum(sys.getsizeof(co) for co in codes.values()), "co_code_bytes", sum(len(co.co_code) for co in codes.values()))
        p("classes", sum(1 for o in objs if isinstance(o, type)))
        p("modules", len(sys.modules))
        p("threads", threading.active_count())
        if tracemalloc.is_tracing():
            cur, peak = tracemalloc.get_traced_memory()
            p("tracemalloc_current", cur, "peak", peak, "overhead", tracemalloc.get_tracemalloc_memory())
            snap = tracemalloc.take_snapshot()
            by_file = {}
            for st in snap.statistics("filename"):
                fn = st.traceback[0].filename
                key = ("django" if "/site-packages/django/" in fn else "jinja2" if "/site-packages/jinja2" in fn else "gunicorn" if "/site-packages/gunicorn" in fn
                       else "app" if "/apps/django_blog/" in fn else "stdlib" if "/py/lib/python" in fn else "frozen/other")
                by_file[key] = by_file.get(key, 0) + st.size
            p("tracemalloc_by_origin", sorted(by_file.items(), key=lambda kv: -kv[1]))
            for st in snap.statistics("filename")[:15]:
                p("tm_top", st)
        del objs, funcs, codes
        try:
            import _sqlite3
            lib = ctypes.CDLL(_sqlite3.__file__)
            lib.sqlite3_memory_used.restype = ctypes.c_longlong
            lib.sqlite3_memory_highwater.restype = ctypes.c_longlong
            p("sqlite_memory_used", lib.sqlite3_memory_used(), "highwater", lib.sqlite3_memory_highwater(0), "lib", _sqlite3.__file__)
        except Exception as e:
            p("sqlite_memory_used failed", repr(e))
        p("status_after", _status())
    _to_file(base + ".pymalloc", sys._debugmallocstats)
    _to_file(base + ".malloc", libc.malloc_stats)

def _run():
    try:
        mode = open("/data/fw/memprobe/ctl").read().strip()
    except OSError:
        mode = "stats"
    tag = mode.split()[-1]
    base = f"{DIR}/py-{os.getpid()}-{tag}"
    try:
        if mode.startswith("stats"):
            _stats(base)
        elif mode.startswith("malloc"):
            _to_file(base + ".malloc", libc.malloc_stats)
        elif mode.startswith("gc"):
            gc.collect(); open(base + ".txt", "w").write("gc done " + _status() + "\n")
        elif mode.startswith("trim"):
            r = libc.malloc_trim(0); open(base + ".txt", "w").write(f"malloc_trim {r} " + _status() + "\n")
    except Exception as e:
        open(base + ".error", "w").write(repr(e))

def post_worker_init(worker):
    signal.signal(signal.SIGURG, lambda s, f: _run())
