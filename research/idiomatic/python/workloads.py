"""Web-app workloads, standard library only. Each class builds its data in
__init__ (not timed) and returns an integer checksum from run() (timed).
ruby/workloads.rb mirrors this file step for step; the checksums match."""

import base64
import hashlib
import hmac
import html
import json
import re
from collections import defaultdict
from datetime import datetime
from typing import NamedTuple
from urllib.parse import parse_qsl


class Rng:
    def __init__(self, seed):
        self.s = seed

    def int(self, n):
        self.s = (self.s * 1103515245 + 12345) & 0x7FFFFFFF
        return self.s % n

    def pick(self, items):
        return items[self.int(len(items))]


FIRST = ("Ada Alan Grace Linus Yukihiro Barbara Ken Dennis Margaret Edsger "
         "Donald Frances Radia Guido Sandi Aaron Eileen Jeremy Kasper Avdi").split()
LAST = ("Lovelace Turing Hopper Torvalds Matsumoto Liskov Thompson Ritchie "
        "Hamilton Dijkstra Knuth Allen Perlman Rossum Metz Patterson Uchitelle").split()
WORDS = ("ruby rails fast startup ship delight agent queue cache stream server "
         "deploy query model view controller test spec gem bundle R&D <script> "
         '"beta" a<b team build scale hire users growth revenue launch').split()
STATUSES = "paid paid paid pending refunded".split()
ROLES = "admin member member member guest".split()
TAGS = "new sale eco gift <hot> limited bundle".split()


def mix(acc, x):
    return (acc * 31 + x) & 0xFFFFFFFF


def sentence(rng, n):
    return " ".join([rng.pick(WORDS) for _ in range(n)])


# 1. Serialize an API payload of orders to JSON, parse it back, total it.
class JsonApi:
    def __init__(self):
        rng = Rng(1)
        self.orders = [
            {
                "id": i,
                "number": f"ORD-{100000 + i}",
                "status": rng.pick(STATUSES),
                "customer": {
                    "id": rng.int(1000),
                    "name": f"{rng.pick(FIRST)} {rng.pick(LAST)}",
                    "email": f"user{rng.int(100000)}@example.com",
                },
                "items": [
                    {"sku": f"SKU-{rng.int(9999)}", "name": sentence(rng, 3),
                     "qty": 1 + rng.int(4), "price_cents": 100 + rng.int(20000)}
                    for _ in range(1 + rng.int(5))
                ],
                "created_at": f"2026-{1 + rng.int(12)}-{1 + rng.int(28)}T10:00:00Z",
                "tags": [rng.pick(TAGS) for _ in range(rng.int(3))],
            }
            for i in range(300)
        ]

    def run(self):
        body = json.dumps(self.orders, separators=(",", ":"))
        total = 0
        for order in json.loads(body):
            for item in order["items"]:
                total += item["qty"] * item["price_cents"]
        return mix(len(body), total)


# 2. Render an HTML product listing with escaping, like a compiled template.
class HtmlRender:
    def __init__(self):
        rng = Rng(2)
        self.user = f"{rng.pick(FIRST)} {rng.pick(LAST)}"
        self.products = [
            {"id": i, "name": sentence(rng, 3), "description": sentence(rng, 25),
             "price_cents": 99 + rng.int(50000), "stock": rng.int(12),
             "tags": [rng.pick(TAGS) for _ in range(rng.int(4))]}
            for i in range(200)
        ]

    @staticmethod
    def price(cents):
        return f"{cents // 100}.{cents % 100:02d}"

    @staticmethod
    def truncate(s, n):
        return f"{s[:n - 3]}..." if len(s) > n else s

    def run(self):
        buf = ["<!DOCTYPE html><html><head><title>Products</title></head><body>"]
        buf.append(f"<header><p>Signed in as {html.escape(self.user)}</p></header><table>")
        for p in self.products:
            if p["stock"] == 0:
                css = "sold-out"
            elif p["stock"] < 5:
                css = "low"
            else:
                css = "ok"
            buf.append(f'<tr class="{css}"><td><a href="/products/{p["id"]}">{html.escape(p["name"])}</a></td>')
            buf.append(f'<td>{html.escape(self.truncate(p["description"], 80))}</td>'
                       f'<td>${self.price(p["price_cents"])}</td><td>')
            for t in p["tags"]:
                buf.append(f'<span class="tag">{html.escape(t)}</span>')
            buf.append("</td></tr>")
        buf.append("</table></body></html>")
        return len("".join(buf))


# 3. Match request paths against Rails-style routes and extract params.
class Route(NamedTuple):
    index: int
    regex: re.Pattern


class Router:
    RESOURCES = ("users posts comments orders products invoices teams projects "
                 "tickets events").split()

    def __init__(self):
        patterns = []
        for r in self.RESOURCES:
            patterns += [f"/{r}", f"/{r}/new", f"/{r}/:id", f"/{r}/:id/edit"]
        patterns += ["/users/:user_id/posts/:id", "/teams/:team_id/projects/:project_id/tickets/:id",
                     "/orders/:order_id/invoices/:id/download", "/search/:query/page/:page"]
        self.routes = []
        for index, pat in enumerate(patterns):
            source = re.sub(r":(\w+)", r"(?P<\1>[^/]+)", pat)
            self.routes.append(Route(index, re.compile(source)))
        rng = Rng(3)
        self.paths = []
        for _ in range(1000):
            i = rng.int(len(patterns) + 3)
            pat = patterns[i] if i < len(patterns) else f"/missing/{rng.int(100)}"
            self.paths.append(re.sub(r":\w+", lambda m: str(1 + rng.int(99999)), pat))

    def match(self, path):
        """Return (index, params) of the first route that matches, or (-1, {})."""
        for route in self.routes:
            if m := route.regex.fullmatch(path):
                return route.index, m.groupdict()
        return -1, {}

    def run(self):
        acc = 0
        for path in self.paths:
            index, params = self.match(path)
            acc = mix(acc, index + 1)
            for value in params.values():
                acc = mix(acc, len(value))
        return acc


# 4. Parse raw HTTP/1.1 requests: request line, headers, query, cookies, form.
class RequestParse:
    def __init__(self):
        rng = Rng(4)
        self.requests = []
        for _ in range(300):
            name = f"{rng.pick(FIRST)}+{rng.pick(LAST)}"
            body = (f"name={name}&email=user{rng.int(9999)}%40example.com&tags={rng.pick(TAGS)}"
                    f"&tags={rng.pick(TAGS)}&note={rng.pick(WORDS)}%20%26%20more")
            self.requests.append(
                f"POST /search?q={rng.pick(WORDS)}+{rng.pick(WORDS)}&page={rng.int(50)}&sort=desc HTTP/1.1\r\n"
                "Host: sfruby.com\r\nUser-Agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0)\r\n"
                "Accept: text/html,application/xhtml+xml\r\nAccept-Language: en-US,en;q=0.9\r\n"
                f"Cookie: session={rng.int(1 << 30)}; theme=dark; locale=en\r\n"
                f"Content-Type: application/x-www-form-urlencoded\r\nContent-Length: {len(body)}\r\n\r\n{body}"
            )

    def run(self):
        acc = 0
        for raw in self.requests:
            head, body = raw.split("\r\n\r\n", 1)
            lines = head.split("\r\n")
            _method, target, _version = lines[0].split()
            _path, query = target.split("?", 1)
            headers = {}
            for line in lines[1:]:
                key, value = line.split(":", 1)
                headers[key.strip().lower()] = value.strip()
            params = parse_qsl(query, keep_blank_values=True)
            cookies = dict(c.strip().split("=", 1) for c in headers["cookie"].split(";"))
            form = (parse_qsl(body, keep_blank_values=True)
                    if headers["content-type"] == "application/x-www-form-urlencoded" else [])
            acc = mix(acc, len(headers) + len(cookies))
            for k, v in params + form:
                acc = mix(acc, len(k) + len(v))
        return acc


# 5. Hydrate model objects from database rows (strings), cast, validate, serialize.
class User:
    EMAIL = re.compile(r"[^@\s]+@[^@\s]+\.[a-z]+", re.IGNORECASE)

    def __init__(self, row):
        self.id = int(row[0])
        self.email = row[1]
        self.name = row[2]
        self.age = int(row[3])
        self.balance_cents = int(row[4])
        self.active = row[5] == "t"
        self.created_at = datetime.fromisoformat(row[6])
        self.role = row[7]
        self.errors = {}

    def is_valid(self):
        self.errors = {}
        if not self.EMAIL.fullmatch(self.email):
            self.errors.setdefault("email", []).append("is invalid")
        if len(self.name) < 2:
            self.errors.setdefault("name", []).append("is too short")
        if not 13 <= self.age <= 120:
            self.errors.setdefault("age", []).append("is out of range")
        if self.role not in ROLES:
            self.errors.setdefault("role", []).append("is not included")
        return not self.errors

    def to_dict(self):
        return {"id": self.id, "email": self.email, "name": self.name, "age": self.age,
                "balance_cents": self.balance_cents, "active": self.active,
                "created_at": self.created_at, "role": self.role}


class OrmHydrate:
    def __init__(self):
        rng = Rng(5)
        self.rows = []
        for i in range(1000):
            email = "broken-email" if rng.int(10) == 0 else f"user{i}@example.com"
            name = "A" if rng.int(20) == 0 else f"{rng.pick(FIRST)} {rng.pick(LAST)}"
            age = str(5 + rng.int(100))
            balance = str(rng.int(1000000))
            active = "t" if rng.int(2) == 0 else "f"
            created = (f"2026-{1 + rng.int(12):02d}-{1 + rng.int(28):02d} "
                       f"{rng.int(24):02d}:{rng.int(60):02d}:{rng.int(60):02d}")
            role = "owner" if rng.int(8) == 0 else rng.pick(ROLES)
            self.rows.append([str(i), email, name, age, balance, active, created, role])

    def run(self):
        acc = 0
        for row in self.rows:
            user = User(row)
            valid = user.is_valid()
            d = user.to_dict()
            acc = mix(acc, 1 if valid else 0)
            acc = mix(acc, d["age"] + d["created_at"].day + d["created_at"].hour + len(user.errors))
            acc = mix(acc, d["balance_cents"] & 0xFFFF)
        return acc


# 6. Business reporting over a collection: filter, group, sum, sort, top N.
class ReportAggregate:
    def __init__(self):
        rng = Rng(6)
        self.orders = [
            {"id": i, "customer_id": rng.int(200), "status": rng.pick(STATUSES),
             "total_cents": 500 + rng.int(100000), "month": 1 + rng.int(12), "items": 1 + rng.int(6)}
            for i in range(3000)
        ]

    def run(self):
        paid = [o for o in self.orders if o["status"] == "paid"]
        by_customer = defaultdict(int)
        for o in paid:
            by_customer[o["customer_id"]] += o["total_cents"]
        top = sorted(by_customer.items(), key=lambda kv: (-kv[1], kv[0]))[:20]
        groups = defaultdict(list)
        for o in paid:
            groups[o["month"]].append(o)
        monthly = {}
        for month, orders in groups.items():
            total = sum(o["total_cents"] for o in orders)
            monthly[month] = {"count": len(orders), "sum": total, "avg": total // len(orders),
                              "items": sum(o["items"] for o in orders)}
        refunds = sum(1 for o in self.orders if o["status"] == "refunded")
        acc = refunds * 10000 // len(self.orders)
        for cid, total in top:
            acc = mix(acc, cid + total)
        for m in sorted(monthly):
            r = monthly[m]
            acc = mix(acc, r["count"] + r["sum"] + r["avg"] + r["items"])
        return acc


# 7. Content processing: slugs, a Markdown subset to HTML, word counts, excerpts.
class TextProcessing:
    SLUG = re.compile(r"[^a-z0-9]+")
    BOLD = re.compile(r"\*\*(.+?)\*\*")
    CODE = re.compile(r"`([^`]+)`")
    LINK = re.compile(r"\[([^\]]+)\]\(([^)]+)\)")
    TAG = re.compile(r"<[^>]+>")

    def __init__(self):
        rng = Rng(7)
        self.posts = []
        for _ in range(150):
            title = f"{sentence(rng, 6)} & {rng.pick(WORDS)}"
            lines = []
            for _ in range(12):
                kind = rng.int(5)
                if kind == 0:
                    lines.append(f"# {sentence(rng, 4)}")
                elif kind == 1:
                    lines.append(f"## {sentence(rng, 5)}")
                else:
                    lines.append(
                        f"{sentence(rng, 8)} **{rng.pick(WORDS)}** with `{rng.pick(WORDS)}` "
                        f"and [{rng.pick(WORDS)}](https://example.com/{rng.int(999)}) {sentence(rng, 6)}")
            self.posts.append({"title": title, "body": "\n".join(lines)})

    def slugify(self, s):
        return self.SLUG.sub("-", s.lower()).strip("-")

    def inline(self, s):
        s = self.BOLD.sub(r"<strong>\1</strong>", s)
        s = self.CODE.sub(r"<code>\1</code>", s)
        return self.LINK.sub(r'<a href="\2">\1</a>', s)

    def markdown(self, text):
        out = []
        for line in html.escape(text).split("\n"):
            if line.startswith("## "):
                out.append(f"<h2>{self.inline(line[3:])}</h2>")
            elif line.startswith("# "):
                out.append(f"<h1>{self.inline(line[2:])}</h1>")
            else:
                out.append(f"<p>{self.inline(line)}</p>")
        return "\n".join(out)

    def excerpt(self, markup, n):
        text = self.TAG.sub("", markup)
        if len(text) <= n:
            return text
        return f"{text[:n].rsplit(' ', 1)[0]}..."

    def run(self):
        acc = 0
        for post in self.posts:
            markup = self.markdown(post["body"])
            acc = mix(acc, len(self.slugify(post["title"])))
            acc = mix(acc, len(markup) + len(post["body"].split()))
            acc = mix(acc, len(self.excerpt(markup, 140)))
        return acc


# 8. Signed session cookies: JSON, base64url, HMAC-SHA256, constant-time verify.
class SessionSign:
    SECRET = b"s3cr3t-key-base-for-the-benchmark-0123456789abcdef"

    def __init__(self):
        rng = Rng(8)
        self.sessions = [
            {"user_id": rng.int(100000), "csrf": f"{rng.int(1 << 30):08x}{rng.int(1 << 30):08x}",
             "flash": sentence(rng, 5), "expires_at": 1_800_000_000 + rng.int(86400)}
            for _ in range(500)
        ]

    def sign(self, data):
        return hmac.new(self.SECRET, data.encode(), hashlib.sha256).hexdigest()

    def run(self):
        acc = 0
        for session in self.sessions:
            payload = json.dumps(session, separators=(",", ":")).encode()
            data = base64.urlsafe_b64encode(payload).rstrip(b"=").decode()
            cookie = f"{data}--{self.sign(data)}"
            value, digest = cookie.rsplit("--", 1)
            if not hmac.compare_digest(digest, self.sign(value)):
                raise ValueError("bad signature")
            decoded = json.loads(base64.urlsafe_b64decode(value + "=" * (-len(value) % 4)))
            acc = mix(acc, decoded["user_id"] + len(cookie))
        return acc


ALL = ["JsonApi", "HtmlRender", "Router", "RequestParse", "OrmHydrate", "ReportAggregate",
       "TextProcessing", "SessionSign"]
