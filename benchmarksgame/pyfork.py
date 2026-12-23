# Runs a Benchmarks Game Python program with the "fork" start method, the
# Linux default the site's Python 3.13 used. macOS defaults to "spawn".
import multiprocessing, runpy, sys
multiprocessing.set_start_method("fork")
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")
