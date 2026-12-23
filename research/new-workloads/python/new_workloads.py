"""Draft web workloads, proposed for the web suite (research/landscape.md explains the
choice). Same contract as web/python/workloads.py: data built in __init__ (not timed),
run() (timed) returns an integer checksum that must equal the Ruby port's
(../ruby/new_workloads.rb). Standard library only.

Imports Rng, mix, sentence and the word lists from web/python/workloads.py; changes
nothing there. Value objects use @dataclass(slots=True), the fastest idiomatic choice
on the Python side; behaviour classes are plain classes."""

import csv
import html
import io
import json
import os
import re
import sys
from collections import defaultdict
from dataclasses import dataclass

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "web", "python"))
from workloads import FIRST, LAST, ROLES, STATUSES, TAGS, WORDS, Rng, Router, mix, sentence  # noqa: E402


def money(cents):
    return f"${cents // 100}.{cents % 100:02d}"


PLANS = "free pro pro team enterprise".split()
CATEGORIES = "books apparel games kitchen garden".split()
STATES = "CA CA CA NY TX WA OR".split()


# 9. API serializers: model objects to nested dicts, computed and conditional fields, JSON.
class SerCustomer:
    __slots__ = ("id", "first_name", "last_name", "email", "plan")

    def __init__(self, id, first_name, last_name, email, plan):
        self.id = id
        self.first_name = first_name
        self.last_name = last_name
        self.email = email
        self.plan = plan

    @property
    def name(self):
        return f"{self.first_name} {self.last_name}"


class SerLineItem:
    __slots__ = ("sku", "name", "qty", "unit_cents")

    def __init__(self, sku, name, qty, unit_cents):
        self.sku = sku
        self.name = name
        self.qty = qty
        self.unit_cents = unit_cents

    @property
    def subtotal_cents(self):
        return self.qty * self.unit_cents


class SerOrder:
    __slots__ = ("id", "number", "status", "customer", "items", "tags", "created_on", "coupon")

    def __init__(self, id, number, status, customer, items, tags, created_on, coupon):
        self.id = id
        self.number = number
        self.status = status
        self.customer = customer
        self.items = items
        self.tags = tags
        self.created_on = created_on
        self.coupon = coupon

    @property
    def total_cents(self):
        return sum(i.subtotal_cents for i in self.items)

    @property
    def is_paid(self):
        return self.status == "paid"


class CustomerSerializer:
    def __init__(self, customer):
        self.customer = customer

    def as_dict(self):
        c = self.customer
        return {"id": c.id, "name": c.name, "email": c.email, "plan": c.plan,
                "avatar_url": f"https://cdn.example.com/avatars/{c.id}.png"}


class LineItemSerializer:
    def __init__(self, item):
        self.item = item

    def as_dict(self):
        i = self.item
        return {"sku": i.sku, "name": i.name, "qty": i.qty,
                "unit_price": money(i.unit_cents), "subtotal_cents": i.subtotal_cents}


class OrderSerializer:
    def __init__(self, order):
        self.order = order

    def as_dict(self):
        o = self.order
        total = o.total_cents
        d = {
            "id": o.id, "number": o.number, "status": o.status,
            "total_cents": total, "total": money(total), "created_on": o.created_on,
            "customer": CustomerSerializer(o.customer).as_dict(),
            "items": [LineItemSerializer(i).as_dict() for i in o.items],
            "tags": o.tags,
            "links": {"self": f"/orders/{o.id}", "customer": f"/customers/{o.customer.id}"},
        }
        if o.coupon:
            d["coupon"] = o.coupon
        if o.is_paid:
            d["receipt_url"] = f"/orders/{o.id}/receipt"
        return d


class Serializer:
    def __init__(self):
        rng = Rng(9)
        customers = [SerCustomer(i, rng.pick(FIRST), rng.pick(LAST), f"user{i}@example.com", rng.pick(PLANS))
                     for i in range(80)]
        self.orders = []
        for i in range(250):
            items = [SerLineItem(f"SKU-{rng.int(9999)}", sentence(rng, 3), 1 + rng.int(4), 99 + rng.int(20000))
                     for _ in range(1 + rng.int(6))]
            status = rng.pick(STATUSES)
            customer = rng.pick(customers)
            tags = [rng.pick(TAGS) for _ in range(rng.int(3))]
            created_on = "2026-%02d-%02d" % (1 + rng.int(12), 1 + rng.int(28))
            coupon = f"SAVE{rng.int(50)}" if rng.int(4) == 0 else None
            self.orders.append(SerOrder(i, f"ORD-{200000 + i}", status, customer, items, tags, created_on, coupon))

    def run(self):
        data = [OrderSerializer(o).as_dict() for o in self.orders]
        body = json.dumps({"data": data, "meta": {"count": len(data), "page": 1}}, separators=(",", ":"))
        return mix(len(body), sum(d["total_cents"] for d in data) & 0xFFFFFF)


# 10. SQL generation from a chainable, immutable query object.
class Query:
    __slots__ = ("table", "wheres", "orders", "limit_value", "offset_value")

    def __init__(self, table, wheres=(), orders=(), limit_value=None, offset_value=None):
        self.table = table
        self.wheres = wheres
        self.orders = orders
        self.limit_value = limit_value
        self.offset_value = offset_value

    def where(self, **conds):
        return Query(self.table, self.wheres + tuple(conds.items()), self.orders, self.limit_value, self.offset_value)

    def order(self, **cols):
        return Query(self.table, self.wheres, self.orders + tuple(cols.items()), self.limit_value, self.offset_value)

    def limit(self, n):
        return Query(self.table, self.wheres, self.orders, n, self.offset_value)

    def offset(self, n):
        return Query(self.table, self.wheres, self.orders, self.limit_value, n)

    def to_sql(self):
        return self._build("*", True)

    def count_sql(self):
        return self._build("COUNT(*)", False)

    @staticmethod
    def _quote(name):
        return f'"{name}"'

    def _build(self, select, paginate):
        quote = self._quote
        binds = []
        sql = f"SELECT {select} FROM {quote(self.table)}"
        if self.wheres:
            conditions = []
            for col, val in self.wheres:
                if val is None:
                    conditions.append(f"{quote(col)} IS NULL")
                elif isinstance(val, list):
                    placeholders = []
                    for v in val:
                        binds.append(v)
                        placeholders.append(f"${len(binds)}")
                    conditions.append(f"{quote(col)} IN ({', '.join(placeholders)})")
                else:
                    binds.append(val)
                    conditions.append(f"{quote(col)} = ${len(binds)}")
            sql += " WHERE " + " AND ".join(conditions)
        if paginate:
            if self.orders:
                sql += " ORDER BY " + ", ".join(f"{quote(col)} {d.upper()}" for col, d in self.orders)
            if self.limit_value is not None:
                sql += f" LIMIT {self.limit_value}"
            if self.offset_value is not None:
                sql += f" OFFSET {self.offset_value}"
        return sql, binds


class QueryBuilder:
    def __init__(self):
        rng = Rng(10)
        self.requests = []
        for _ in range(1500):
            account_id = 1 + rng.int(500)
            status = None if rng.int(3) == 0 else rng.pick(STATUSES)
            tags = [rng.pick(TAGS) for _ in range(rng.int(4))]
            customer_id = 1 + rng.int(9999) if rng.int(5) == 0 else None
            page = rng.int(20)
            self.requests.append({"account_id": account_id, "status": status, "tags": tags,
                                  "customer_id": customer_id, "page": page})

    def run(self):
        acc = 0
        base = Query("orders")
        for req in self.requests:
            scope = base.where(account_id=req["account_id"], deleted_at=None)
            if req["status"]:
                scope = scope.where(status=req["status"])
            if req["tags"]:
                scope = scope.where(tag=req["tags"])
            if req["customer_id"]:
                scope = scope.where(customer_id=req["customer_id"])
            for sql, binds in (scope.order(created_at="desc", id="desc").limit(25).offset(req["page"] * 25).to_sql(),
                               scope.count_sql()):
                acc = mix(acc, len(sql) + len(binds))
                for b in binds:
                    acc = mix(acc, b if isinstance(b, int) else len(b))
        return acc


# 11. Authorization policies: look up the record's policy class, build it, call the action.
class Account:
    __slots__ = ("id", "role", "team_ids")

    def __init__(self, id, role, team_ids):
        self.id = id
        self.role = role
        self.team_ids = team_ids


@dataclass(slots=True)
class Post:
    id: int
    author_id: int
    team_id: int
    published: bool
    archived: bool


@dataclass(slots=True)
class Comment:
    id: int
    author_id: int
    post_author_id: int
    locked: bool


@dataclass(slots=True)
class Project:
    id: int
    owner_id: int
    team_id: int
    visibility: str


@dataclass(slots=True)
class Invoice:
    id: int
    team_id: int
    status: str
    amount_cents: int


class ApplicationPolicy:
    __slots__ = ("user", "record")

    def __init__(self, user, record):
        self.user = user
        self.record = record

    def index(self):
        return False

    def show(self):
        return False

    def create(self):
        return False

    def update(self):
        return False

    def destroy(self):
        return False

    def _admin(self):
        return self.user.role == "admin"

    def _guest(self):
        return self.user.role == "guest"

    def _member_of(self, team_id):
        return team_id in self.user.team_ids


class PostPolicy(ApplicationPolicy):
    __slots__ = ()

    def index(self):
        return True

    def show(self):
        return self.record.published or self._author() or self._admin()

    def create(self):
        return not self._guest()

    def update(self):
        return not self.record.archived and (self._author() or self._admin())

    def destroy(self):
        return self._admin() or (self._author() and not self.record.published)

    def _author(self):
        return self.record.author_id == self.user.id


class CommentPolicy(ApplicationPolicy):
    __slots__ = ()

    def index(self):
        return True

    def show(self):
        return True

    def create(self):
        return not self._guest() and not self.record.locked

    def update(self):
        return self.record.author_id == self.user.id and not self.record.locked

    def destroy(self):
        return self._admin() or self.record.author_id == self.user.id or self.record.post_author_id == self.user.id


class ProjectPolicy(ApplicationPolicy):
    __slots__ = ()

    def index(self):
        return not self._guest()

    def show(self):
        v = self.record.visibility
        if v == "public":
            return True
        if v == "team":
            return self._member_of(self.record.team_id) or self._admin()
        return self.record.owner_id == self.user.id or self._admin()

    def create(self):
        return not self._guest()

    def update(self):
        return (self.record.owner_id == self.user.id
                or (self._member_of(self.record.team_id) and self.user.role == "member")
                or self._admin())

    def destroy(self):
        return self.record.owner_id == self.user.id or self._admin()


class InvoicePolicy(ApplicationPolicy):
    __slots__ = ()

    def index(self):
        return self._member_of(self.record.team_id) or self._admin()

    def show(self):
        return self.index()

    def create(self):
        return self._admin()

    def update(self):
        return self._admin() and self.record.status != "paid"

    def destroy(self):
        return self._admin() and self.record.status == "pending"


class Policy:
    POLICIES = {Post: PostPolicy, Comment: CommentPolicy, Project: ProjectPolicy, Invoice: InvoicePolicy}
    ACTIONS = ("index", "show", "create", "update", "destroy")
    VISIBILITY = "public team team private".split()

    def __init__(self):
        rng = Rng(11)
        users = []
        for i in range(60):
            role = rng.pick(ROLES)
            users.append(Account(i, role, set(rng.int(12) for _ in range(rng.int(4)))))
        records = []
        for i in range(400):
            kind = rng.int(4)
            if kind == 0:
                author, team = rng.int(60), rng.int(12)
                published = rng.int(3) != 0
                records.append(Post(i, author, team, published, rng.int(6) == 0))
            elif kind == 1:
                author, post_author = rng.int(60), rng.int(60)
                records.append(Comment(i, author, post_author, rng.int(8) == 0))
            elif kind == 2:
                owner, team = rng.int(60), rng.int(12)
                records.append(Project(i, owner, team, rng.pick(self.VISIBILITY)))
            else:
                team = rng.int(12)
                status = rng.pick(STATUSES)
                records.append(Invoice(i, team, status, 1000 + rng.int(100000)))
        self.checks = []
        for _ in range(8000):
            user = rng.pick(users)
            record = rng.pick(records)
            self.checks.append((user, record, rng.pick(self.ACTIONS)))

    def run(self):
        acc = 0
        policies = self.POLICIES
        for user, record, action in self.checks:
            allowed = getattr(policies[type(record)](user, record), action)()
            acc = mix(acc, 1 if allowed else 2)
        return acc


# 12. Checkout pricing: subtotal, polymorphic promotion rules, shipping, tax, integer cents.
@dataclass(slots=True)
class Item:
    sku: str
    category: str
    unit_cents: int
    qty: int


@dataclass(slots=True)
class Cart:
    items: list
    coupon: str | None
    state: str
    member: bool


@dataclass(slots=True)
class Adjustment:
    label: str
    cents: int


@dataclass(slots=True)
class Receipt:
    subtotal: int
    adjustments: list
    discount: int
    shipping: int
    tax: int
    total: int


class CategoryPercent:
    def __init__(self, category, bps):
        self.category = category
        self.bps = bps

    def apply(self, cart, subtotal):
        cents = sum(i.unit_cents * i.qty * self.bps // 10000 if i.category == self.category else 0
                    for i in cart.items)
        if cents > 0:
            return Adjustment(f"{self.bps // 100}% off {self.category}", cents)
        return None


class BuyXGetY:
    def __init__(self, category, x, y):
        self.category = category
        self.x = x
        self.y = y

    def apply(self, cart, subtotal):
        cents = 0
        for i in cart.items:
            if i.category != self.category:
                continue
            cents += i.qty // (self.x + self.y) * self.y * i.unit_cents
        if cents > 0:
            return Adjustment(f"Buy {self.x} get {self.y} {self.category}", cents)
        return None


class Coupon:
    def __init__(self, code, cents, min_subtotal):
        self.code = code
        self.cents = cents
        self.min_subtotal = min_subtotal

    def apply(self, cart, subtotal):
        if cart.coupon == self.code and subtotal >= self.min_subtotal:
            return Adjustment(f"Coupon {self.code}", self.cents)
        return None


class MemberPercent:
    def __init__(self, bps):
        self.bps = bps

    def apply(self, cart, subtotal):
        if cart.member:
            return Adjustment(f"Member {self.bps // 100}%", subtotal * self.bps // 10000)
        return None


class Checkout:
    RULES = (CategoryPercent("books", 1500), CategoryPercent("garden", 1000), BuyXGetY("games", 2, 1),
             Coupon("WELCOME10", 1000, 5000), Coupon("BIGSPENDER", 2500, 20000), MemberPercent(500))
    TAX_BPS = {"CA": 725, "NY": 400, "TX": 625, "WA": 650, "OR": 0}
    COUPONS = (None, None, "WELCOME10", "BIGSPENDER", "EXPIRED")

    @classmethod
    def price(cls, cart):
        subtotal = sum(i.unit_cents * i.qty for i in cart.items)
        adjustments = [a for rule in cls.RULES if (a := rule.apply(cart, subtotal)) is not None]
        discount = min(sum(a.cents for a in adjustments), subtotal)
        taxable = subtotal - discount
        count = sum(i.qty for i in cart.items)
        shipping = 0 if taxable >= 50000 else 599 + ((count - 3) * 150 if count > 3 else 0)
        tax = (taxable * cls.TAX_BPS[cart.state] + 5000) // 10000
        return Receipt(subtotal, adjustments, discount, shipping, tax, taxable + shipping + tax)

    def __init__(self):
        rng = Rng(12)
        self.carts = []
        for _ in range(1200):
            items = [Item(f"SKU-{rng.int(9999)}", rng.pick(CATEGORIES), 199 + rng.int(9000), 1 + rng.int(5))
                     for _ in range(1 + rng.int(7))]
            coupon = rng.pick(self.COUPONS)
            state = rng.pick(STATES)
            self.carts.append(Cart(items, coupon, state, rng.int(3) == 0))

    def run(self):
        acc = 0
        for cart in self.carts:
            r = self.price(cart)
            acc = mix(acc, r.total)
            acc = mix(acc, r.discount + r.shipping + r.tax)
            for a in r.adjustments:
                acc = mix(acc, len(a.label) + a.cents)
        return acc


# 13. A page rendered from a tree of view components into one buffer.
class Html:
    __slots__ = ()

    @staticmethod
    def h(s):
        return html.escape(s)

    def open_tag(self, buf, name, attrs):
        buf.append("<")
        buf.append(name)
        h = html.escape
        for k, v in attrs.items():
            buf.append(f' {k}="{h(v)}"')
        buf.append(">")

    @staticmethod
    def close_tag(buf, name):
        buf.append("</")
        buf.append(name)
        buf.append(">")


class Badge(Html):
    __slots__ = ("label",)

    def __init__(self, label):
        self.label = label

    def call(self, buf):
        self.open_tag(buf, "span", {"class": f"badge badge-{len(self.label) % 3}"})
        buf.append(self.h(self.label))
        self.close_tag(buf, "span")


class Button(Html):
    __slots__ = ("label", "href", "variant")

    def __init__(self, label, href, variant):
        self.label = label
        self.href = href
        self.variant = variant

    def call(self, buf):
        self.open_tag(buf, "a", {"class": f"btn btn-{self.variant}", "href": self.href, "role": "button"})
        buf.append(self.h(self.label))
        self.close_tag(buf, "a")


class Card(Html):
    __slots__ = ("product", "badges", "button")

    def __init__(self, product):
        self.product = product
        self.badges = [Badge(t) for t in product["tags"]]
        if product["stock"] == 0:
            self.button = Button("Notify me", f"/products/{product['id']}/notify", "secondary")
        else:
            self.button = Button("Add to cart", f"/cart?add={product['id']}", "primary")

    def call(self, buf):
        p = self.product
        self.open_tag(buf, "article", {"class": "card card-low" if p["stock"] < 5 else "card",
                                       "id": f"product-{p['id']}"})
        self.open_tag(buf, "h3", {})
        buf.append(self.h(p["name"]))
        self.close_tag(buf, "h3")
        self.open_tag(buf, "p", {"class": "price"})
        buf.append(money(p["price_cents"]))
        self.close_tag(buf, "p")
        for b in self.badges:
            b.call(buf)
        self.button.call(buf)
        self.close_tag(buf, "article")


class NavBar(Html):
    __slots__ = ("user", "links")

    def __init__(self, user, links):
        self.user = user
        self.links = links

    def call(self, buf):
        self.open_tag(buf, "nav", {"class": "nav"})
        for label, href in self.links:
            self.open_tag(buf, "a", {"href": href})
            buf.append(self.h(label))
            self.close_tag(buf, "a")
        self.open_tag(buf, "span", {"class": "user"})
        buf.append(self.h(self.user))
        self.close_tag(buf, "span")
        self.close_tag(buf, "nav")


class Pagination(Html):
    __slots__ = ("page", "pages")

    def __init__(self, page, pages):
        self.page = page
        self.pages = pages

    def call(self, buf):
        self.open_tag(buf, "ul", {"class": "pagination"})
        for n in range(1, self.pages + 1):
            self.open_tag(buf, "li", {"class": "active" if n == self.page else "page"})
            self.open_tag(buf, "a", {"href": f"?page={n}"})
            buf.append(str(n))
            self.close_tag(buf, "a")
            self.close_tag(buf, "li")
        self.close_tag(buf, "ul")


class Page(Html):
    __slots__ = ("title", "children")

    def __init__(self, title, children):
        self.title = title
        self.children = children

    def call(self, buf):
        buf.append("<!DOCTYPE html><html><head><title>")
        buf.append(self.h(self.title))
        buf.append("</title></head><body>")
        for c in self.children:
            c.call(buf)
        buf.append("</body></html>")


class ComponentRender:
    LINKS = (("Home", "/"), ("Shop", "/products"), ("R&D", "/lab"), ("Cart", "/cart"))

    def __init__(self):
        rng = Rng(13)
        self.user = f"{rng.pick(FIRST)} {rng.pick(LAST)}"
        self.products = []
        for i in range(240):
            name = sentence(rng, 3)
            price = 99 + rng.int(50000)
            stock = rng.int(12)
            tags = [rng.pick(TAGS) for _ in range(rng.int(4))]
            self.products.append({"id": i, "name": name, "price_cents": price, "stock": stock, "tags": tags})

    def run(self):
        acc = 0
        for page, start in enumerate(range(0, len(self.products), 40), 1):
            slice_ = self.products[start:start + 40]
            tree = Page(f"Products, page {page}",
                        [NavBar(self.user, self.LINKS), *[Card(p) for p in slice_], Pagination(page, 6)])
            buf = []
            tree.call(buf)
            acc = mix(acc, len("".join(buf)))
        return acc


# 14. A form submission: permit, coerce, validate, collect error messages.
class Signup:
    __slots__ = ("name", "email", "age", "plan", "newsletter", "password", "password_confirmation",
                 "website", "errors")
    TRUE_VALUES = frozenset(("1", "true", "on", "yes"))
    PLANS = ("free", "pro", "team")
    EMAIL = re.compile(r"[^@\s]+@[^@\s]+\.[a-z]+", re.IGNORECASE)

    def __init__(self, params):
        self.name = (params.get("name") or "").strip()
        self.email = (params.get("email") or "").strip().lower()
        try:
            self.age = int(params.get("age") or "")
        except ValueError:
            self.age = None
        self.plan = params.get("plan", "free")
        self.newsletter = params.get("newsletter") in self.TRUE_VALUES
        self.password = params.get("password") or ""
        self.password_confirmation = params.get("password_confirmation") or ""
        self.website = params.get("website")
        self.errors = {}

    def add(self, attr, message):
        self.errors.setdefault(attr, []).append(message)

    def is_valid(self):
        self.errors = {}
        if not self.name:
            self.add("name", "can't be blank")
        elif len(self.name) < 2 or len(self.name) > 50:
            self.add("name", "is the wrong length")
        if not self.EMAIL.fullmatch(self.email):
            self.add("email", "is invalid")
        if self.age is None:
            self.add("age", "is not a number")
        elif self.age < 13 or self.age > 120:
            self.add("age", "must be between 13 and 120")
        if self.plan not in self.PLANS:
            self.add("plan", "is not included in the list")
        if len(self.password) < 8:
            self.add("password", "is too short (minimum is 8 characters)")
        if self.password != self.password_confirmation:
            self.add("password_confirmation", "doesn't match Password")
        if self.website and not self.website.startswith("https://"):
            self.add("website", "must start with https://")
        return not self.errors

    def full_messages(self):
        out = []
        for attr, messages in self.errors.items():
            label = attr.replace("_", " ").capitalize()
            out.extend(f"{label} {m}" for m in messages)
        return out


class FormValidate:
    PERMITTED = ("name", "email", "age", "plan", "newsletter", "password", "password_confirmation", "website")

    def __init__(self):
        rng = Rng(14)
        self.submissions = []
        for i in range(1500):
            password = "short" if rng.int(6) == 0 else f"pw-{rng.int(1 << 30)}-secret"
            name = " " if rng.int(25) == 0 else f"{rng.pick(FIRST)} {rng.pick(LAST)}"
            email = "not-an-email" if rng.int(10) == 0 else f"User{i}@Example.com "
            age = "abc" if rng.int(20) == 0 else str(8 + rng.int(110))
            plan = rng.pick(PLANS)
            newsletter = rng.pick(["1", "0", "true", "false", "on"])
            confirmation = "typo" if rng.int(8) == 0 else password
            user = {"name": name, "email": email, "age": age, "plan": plan, "newsletter": newsletter,
                    "password": password, "password_confirmation": confirmation, "admin": "true", "role": "owner"}
            if rng.int(3) == 0:
                user["website"] = f"https://example.com/{i}" if rng.int(2) == 0 else "example.com"
            if rng.int(9) == 0:
                del user["plan"]
            self.submissions.append({"user": user, "commit": "Sign up", "authenticity_token": f"tok{i}"})

    def run(self):
        acc = 0
        permitted_keys = self.PERMITTED
        for params in self.submissions:
            user = params["user"]
            permitted = {k: user[k] for k in permitted_keys if k in user}
            form = Signup(permitted)
            valid = form.is_valid()
            acc = mix(acc, 1 if valid else 0)
            acc = mix(acc, len(permitted) + (form.age or 0) + (7 if form.newsletter else 3))
            for m in form.full_messages():
                acc = mix(acc, len(m))
        return acc


# 15. CSV import (expected to favour Python: its csv module is C, Ruby's csv gem is Ruby).
class CsvImport:
    def __init__(self):
        rng = Rng(15)
        lines = ["id,name,email,plan,amount_cents,signed_up,notes"]
        for i in range(2000):
            kind = rng.int(4)
            if kind == 0:
                note = ""
            elif kind == 1:
                note = sentence(rng, 4)
            elif kind == 2:
                s = sentence(rng, 3)
                note = f"{s}, {rng.pick(WORDS)}"
            else:
                note = f'said "{rng.pick(WORDS)}" twice'
            if '"' in note or "," in note:
                note = '"' + note.replace('"', '""') + '"'
            name = f"{rng.pick(FIRST)} {rng.pick(LAST)}"
            plan = rng.pick(PLANS)
            amount = rng.int(100000)
            month = 1 + rng.int(12)
            day = 1 + rng.int(28)
            lines.append(f"{i},{name},user{i}@example.com,{plan},{amount},2026-{month:02d}-{day:02d},{note}")
        self.text = "\n".join(lines) + "\n"

    def run(self):
        acc = 0
        revenue = defaultdict(int)
        for row in csv.DictReader(io.StringIO(self.text)):
            amount = int(row["amount_cents"])
            revenue[row["plan"]] += amount
            acc = mix(acc, len(row["name"]) + len(row["notes"]) + int(row["signed_up"][5:7]))
        for plan in sorted(revenue):
            acc = mix(acc, revenue[plan] & 0xFFFFFF)
        return acc


# 16. Router's routes and paths matched with a segment tree (Rails Journey, Roda, Litestar
# design) instead of one regex per route; the checksum equals Router's.
class Node:
    __slots__ = ("static", "param", "route")

    def __init__(self):
        self.static = {}
        self.param = None
        self.route = None


class TreeRouter:
    def __init__(self):
        patterns = []
        for r in Router.RESOURCES:
            patterns += [f"/{r}", f"/{r}/new", f"/{r}/:id", f"/{r}/:id/edit"]
        patterns += ["/users/:user_id/posts/:id", "/teams/:team_id/projects/:project_id/tickets/:id",
                     "/orders/:order_id/invoices/:id/download", "/search/:query/page/:page"]
        self.root = Node()
        for i, pat in enumerate(patterns):
            node = self.root
            names = []
            for seg in pat.split("/")[1:]:
                if seg.startswith(":"):
                    names.append(seg[1:])
                    if node.param is None:
                        node.param = Node()
                    node = node.param
                else:
                    child = node.static.get(seg)
                    if child is None:
                        child = node.static[seg] = Node()
                    node = child
            if node.route is None:
                node.route = (i, names)
        rng = Rng(3)
        self.paths = []
        for _ in range(1000):
            i = rng.int(len(patterns) + 3)
            pat = patterns[i] if i < len(patterns) else f"/missing/{rng.int(100)}"
            self.paths.append(re.sub(r":\w+", lambda m: str(1 + rng.int(99999)), pat))

    def match(self, node, segs, i, values):
        if i == len(segs):
            return node.route
        seg = segs[i]
        child = node.static.get(seg)
        if child is not None:
            route = self.match(child, segs, i + 1, values)
            if route is not None:
                return route
        child = node.param
        if child is not None:
            values.append(seg)
            route = self.match(child, segs, i + 1, values)
            if route is not None:
                return route
            values.pop()
        return None

    def run(self):
        acc = 0
        for path in self.paths:
            values = []
            route = self.match(self.root, path.split("/")[1:], 0, values)
            if route is None:
                index, params = -1, {}
            else:
                index, names = route
                params = dict(zip(names, values))
            acc = mix(acc, index + 1)
            for v in params.values():
                acc = mix(acc, len(v))
        return acc


# 17. Webhook ingestion (expected to favour Python): camelCase JSON keys to snake_case,
# as inflection.underscore and ActiveSupport's underscore do.
CAMEL_ACRONYM = re.compile(r"([A-Z\d]+)([A-Z][a-z])")
CAMEL = re.compile(r"([a-z\d])([A-Z])")


def underscore(word):
    return CAMEL.sub(r"\1_\2", CAMEL_ACRONYM.sub(r"\1_\2", word)).lower()


def deep_snake(obj):
    if isinstance(obj, dict):
        return {underscore(k): deep_snake(v) for k, v in obj.items()}
    if isinstance(obj, list):
        return [deep_snake(v) for v in obj]
    return obj


class WebhookIngest:
    EVENTS = "order.paid order.refunded customer.updated invoice.finalized".split()

    def __init__(self):
        rng = Rng(17)
        self.bodies = []
        for i in range(300):
            event_id = f"evt_{rng.int(1 << 30)}"
            event_type = rng.pick(self.EVENTS)
            created = 1_800_000_000 + rng.int(86400)
            livemode = rng.int(2) == 0
            email = f"user{rng.int(9999)}@example.com"
            items = [{"productId": f"prod_{rng.int(999)}", "SKUCode": f"SKU-{rng.int(9999)}",
                      "unitPriceCents": 100 + rng.int(20000), "quantity": 1 + rng.int(4),
                      "taxBehavior": "exclusive"}
                     for _ in range(1 + rng.int(5))]
            line1 = f"{rng.int(999)} Market St"
            postal = str(94100 + rng.int(60))
            utm = rng.pick(WORDS)
            variant = f"B{rng.int(4)}"
            self.bodies.append(json.dumps({
                "eventId": event_id, "eventType": event_type, "apiVersion": "2026-11-01",
                "createdAt": created, "livemode": livemode,
                "data": {
                    "orderId": f"ord_{i}", "customerEmail": email, "lineItems": items,
                    "shippingAddress": {"line1": line1, "postalCode": postal, "countryCode": "US", "isPOBox": False},
                    "metadata": {"utmSource": utm, "abTestVariant": variant},
                },
            }, separators=(",", ":")))

    def run(self):
        acc = 0
        for body in self.bodies:
            event = deep_snake(json.loads(body))
            data = event["data"]
            total = sum(li["unit_price_cents"] * li["quantity"] for li in data["line_items"])
            acc = mix(acc, total & 0xFFFF)
            acc = mix(acc, len(data["shipping_address"]["postal_code"]) + len(event["event_type"]))
            for k in data:
                acc = mix(acc, len(k))
            for k in data["shipping_address"]:
                acc = mix(acc, len(k))
        return acc


NEW = ["Serializer", "QueryBuilder", "Policy", "Checkout", "ComponentRender", "FormValidate", "CsvImport",
       "TreeRouter", "WebhookIngest"]
