"""In-process instructions-retired counter (macOS proc_pid_rusage, RUSAGE_INFO_V4)."""
import ctypes, os
_lib = ctypes.CDLL(None)
_buf = ctypes.create_string_buffer(512)
_pid = os.getpid()
def now():
    _lib.proc_pid_rusage(_pid, 4, _buf)
    return int.from_bytes(_buf.raw[248:256], "little")
def per(fn, n=30):
    fn()
    a = now()
    for _ in range(n):
        fn()
    return (now() - a) // n
