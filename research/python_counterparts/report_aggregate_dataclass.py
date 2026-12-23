"""Counterpart of web/ruby/variants/report_aggregate_data.rb: each order is a
slots dataclass instead of a dict. Everything else is workloads.ReportAggregate."""
from collections import defaultdict
from dataclasses import dataclass

import _run
from workloads import STATUSES, Rng, mix


@dataclass(slots=True, frozen=True)
class Order:
    id: int
    customer_id: int
    status: str
    total_cents: int
    month: int
    items: int


class ReportAggregate:
    def __init__(self):
        rng = Rng(6)
        self.orders = [
            Order(id=i, customer_id=rng.int(200), status=rng.pick(STATUSES),
                  total_cents=500 + rng.int(100000), month=1 + rng.int(12), items=1 + rng.int(6))
            for i in range(3000)
        ]

    def run(self):
        paid = [o for o in self.orders if o.status == "paid"]
        by_customer = defaultdict(int)
        for o in paid:
            by_customer[o.customer_id] += o.total_cents
        top = sorted(by_customer.items(), key=lambda kv: (-kv[1], kv[0]))[:20]
        groups = defaultdict(list)
        for o in paid:
            groups[o.month].append(o)
        monthly = {}
        for month, os_ in groups.items():
            total = sum(o.total_cents for o in os_)
            monthly[month] = {"count": len(os_), "sum": total, "avg": total // len(os_),
                              "items": sum(o.items for o in os_)}
        refunds = sum(1 for o in self.orders if o.status == "refunded")
        acc = refunds * 10000 // len(self.orders)
        for cid, total in top:
            acc = mix(acc, cid + total)
        for m in sorted(monthly):
            r = monthly[m]
            acc = mix(acc, r["count"] + r["sum"] + r["avg"] + r["items"])
        return acc


if __name__ == "__main__":
    _run.run(ReportAggregate)
