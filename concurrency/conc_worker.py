"""Importable worker for subinterpreters (the pool pickles the function by name)."""


def work(name, per):
    import workloads
    bench = getattr(workloads, name)()
    for _ in range(per):
        bench.run()
    return per
