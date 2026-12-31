"""Released Ruby 4.1.0 against released Python 3.15.3 on a Fly.io performance-8x machine (Linux, x86-64, GCC 14).

Used by bench/run.py and benchmarksgame/run.py when BENCH_CONFIGS=fly. Builds: Ruby from vm.sh in research/fly-pgo
(o3: the default -O3 build; pgo-lto: PGO + LTO trained on Ruby's own tests); Python from research/frameworks/fly
(fw.sh python: the official Docker image recipe, --enable-optimizations --with-lto) and pybuild.sh (the same recipe
plus the JIT, the free-threaded build, or the tail-calling interpreter built with clang 21).
"""
R = "/data/r41/opt"


def ruby(build, *flags):
    return {"lang": "ruby", "cmd": [f"{R}/{build}/bin/ruby", *flags]}


CONFIGS = {
    "ruby-4.1.0":          ruby("o3"),
    "ruby-4.1.0-yjit":     ruby("o3", "--yjit"),
    "ruby-4.1.0-zjit":     ruby("o3", "--zjit"),
    "ruby-4.1.0-pgo-yjit": ruby("pgo-lto", "--yjit"),
    "ruby-4.1.0-pgo-zjit": ruby("pgo-lto", "--zjit"),
    "python-3.15.3":       {"lang": "python", "cmd": ["/data/fw/py/bin/python3"]},
    "python-3.15.3-jit":   {"lang": "python", "cmd": ["/data/lang/py-jit/bin/python3"], "env": {"PYTHON_JIT": "1"}},
    "python-3.15.3-ft":    {"lang": "python", "cmd": ["/data/lang/py-ft/bin/python3.15t"]},
    "python-3.15.3-tc":    {"lang": "python", "cmd": ["/data/lang/py-tc/bin/python3"]},
}
