"""Shared runner for the Python counterparts: patch one class into workloads,
then run web/python/harness.py with the remaining arguments, so the output has
the same format bench/run.py parses.

Usage: opt/python-main/bin/python3 research/python_counterparts/<file>.py NAME [iterations] [inner]
"""
import os
import runpy
import sys

WEB_PY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "web", "python")
sys.path.insert(0, os.path.abspath(WEB_PY))
import workloads  # noqa: E402


def run(cls):
    setattr(workloads, cls.__name__, cls)
    sys.argv = [os.path.join(WEB_PY, "harness.py")] + sys.argv[1:]
    runpy.run_path(sys.argv[0], run_name="__main__")
