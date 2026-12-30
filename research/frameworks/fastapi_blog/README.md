# FastAPI blog

The blog from `../PLAN.md`, written the way FastAPI's own docs write an app: SQLModel with a session
dependency (the "SQL (Relational) Databases" tutorial), `Jinja2Templates`, form models, and
`fastapi run --workers N` for production. Same schema, same seed, same four endpoints and the same
database work as `../rails_blog` and `../django_blog`.

## Versions

Latest releases on PyPI on December 28, 2026, pinned in `requirements.txt`: fastapi 0.170.1 (with the
`[standard]` extra the docs install), sqlmodel 0.0.55, jinja2 3.1.6, uvicorn 0.58.0 (`[standard]`,
which brings uvloop 0.24.0 and httptools 0.9.0; uvicorn uses both automatically), python-multipart
0.0.37, fastapi-csrf-protect 1.0.7. They resolve to starlette 1.11.2, pydantic 2.14.4 and
SQLAlchemy 2.1.10. pydantic-core, uvloop and httptools all publish cp315 manylinux x86_64 wheels, so
Python 3.15.3 on the bench machine needs no compiler.

Tested locally on Python 3.14.5 (Homebrew). No 3.15 is installed on this Mac, and the
`opt/python-main` build is 3.16.0a3, which has no pydantic-core wheel.

## Run it

```bash
cd research/frameworks/fastapi_blog
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
[ -f ../seed/seed.json ] || python3 ../seed/make_seed.py ../seed/seed.json
.venv/bin/python seed.py              # creates blog.db: 50 authors, 2000 posts, 20306 comments, 30 tags, 6000 post_tags
cp blog.db pristine.db                # for resetting between runs
CSRF_SECRET_KEY=... .venv/bin/fastapi run main.py --workers 8 --host :: --port 8000
```

`seed.py` reads `$SEED_JSON` or `../seed/seed.json` (or a path argument), drops and creates the
tables, loads the rows and checkpoints the WAL into `blog.db`. With `--workers 1` (the default),
uvicorn serves from the `fastapi run` process itself.

## Endpoints

| Endpoint | Queries | Rails | Django |
|---|---|---|---|
| `GET /posts?page=N` (and `/`) | 3: `COUNT`, posts `LEFT JOIN authors`, tags `IN (...)` | 5 | 3 |
| `GET /posts/:id` | 3: post `LEFT JOIN authors`, tags `IN (...)`, 20 newest comments | 5 | 3 |
| `GET /api/posts?page=N` | 2: posts `LEFT JOIN authors`, tags `IN (...)` | 4 | 2 |
| `POST /posts/:id/comments` | 3: post, `INSERT` comment, `UPDATE posts SET comments_count = comments_count + 1` | 3 | 3 |

Counted from SQLAlchemy's statement log (the `before_cursor_execute` event, the same SQL `echo=True`
prints) and, for Django, `CaptureQueriesContext`; Rails' counts are from `../PLAN.md`. The posts
query uses `joinedload(Post.author)` and `selectinload(Post.tags)`, which is what SQLAlchemy's docs
recommend for a many-to-one and a collection, and it comes out the same as Django's
`select_related` plus `prefetch_related`. The index counts posts for its "Page N of M" line, like
Rails' `Post.count` and Django's `Paginator`.

The POST sets the counter with `post.comments_count = Post.comments_count + 1`, SQLAlchemy's way of
putting a SQL expression into the flush, so the `UPDATE` is atomic across worker processes. 3,000
concurrent POSTs over 4 workers left the counter equal to the row count.

## JSON

`/api/posts` declares `response_model=PostPage`, so FastAPI serializes with Pydantic, as its docs
recommend. That output is **byte-identical to the Rails app** on pages 1, 2, 40, 80 and 81 (checked
against a local Puma running `../rails_blog` on a fresh seed). Against Django it parses to the same
value with the same key order, but the bytes differ in two ways, both from Django's `JsonResponse`
using `json.dumps` defaults:

- separators: Django writes `", "` and `": "`, FastAPI and Rails write `","` and `":"`;
- non-ASCII: Django escapes the excerpt's ellipsis as `…`, FastAPI and Rails write the UTF-8 bytes.

So page 1 is 10,044 bytes here and in Rails and 10,571 in Django. `json.dumps(django_page)` with
`separators=(",", ":"), ensure_ascii=False` reproduces this app's bytes exactly. Dates come out as
`2026-09-08T00:00:00Z` in all three: SQLModel 0.0.55 stores `datetime` fields as UTC and returns
them timezone-aware, and Pydantic writes UTC as `Z`.

## CSRF

FastAPI has no CSRF protection of its own. This app uses **fastapi-csrf-protect**: it is written for
FastAPI as a `CsrfProtect` dependency that reads the form FastAPI has parsed, it is maintained (1.0.7, September 2025), and it is the most downloaded FastAPI-specific CSRF
package (about 160,000 a month on pypistats in December 2026). starlette-csrf (about 144,000 a
month) had its last release in 2023 and reads the token only from a header, so a plain HTML form
can't use it. asgi-csrf (about 212,000 a month) is Datasette's CSRF middleware, a generic ASGI
wrapper with no FastAPI integration.

It uses a signed double-submit cookie. `GET /posts/:id` makes a token pair, puts the token in the
form and the signed token in a cookie. The POST runs an `async def` dependency that compares the two
before the endpoint runs.

- Form field: `csrf_token` (hex, needs no URL encoding).
- Cookie: `fastapi-csrf-token` (HttpOnly, SameSite=Lax, valid for 3,600 seconds).
- Secret: `CSRF_SECRET_KEY` in the environment. All workers need the same value.
- A missing cookie or token answers 400, a wrong token 401 (the library's codes, through the
  exception handler its README shows). Rails answers 422 and Django 403.

## `def` or `async def`

The endpoints are plain `def`, as in the SQL databases tutorial: the SQLModel session is
synchronous, and FastAPI runs `def` endpoints and `def` dependencies (here `get_session`) in its
threadpool so they don't block the event loop. That is also why the engine has
`check_same_thread=False`, which the tutorial sets: the session dependency and the endpoint can run
on different threadpool threads. The one `async def` is the CSRF dependency, because
fastapi-csrf-protect's `validate_csrf` is a coroutine; it only reads the cookie and the form FastAPI
has already parsed, so it does no blocking work on the loop.

## Production settings

- `fastapi run`, the production command in FastAPI's deployment docs (uvicorn, no reload).
  `--workers N` uses uvicorn's process manager.
- No debug mode: FastAPI's `debug` is off by default and `fastapi run` doesn't turn it on.
- Access log: uvicorn's default, one line per request to stdout. `fastapi run` has no switch for it,
  so it stays on. (Gunicorn, which runs Django, logs no requests by default; Rails logs every
  request.)
- SQLite: the same settings the Django app copies from Rails 8 (WAL, `synchronous=NORMAL`, 128 MB
  mmap, journal size limit, `cache_size=2000`), set in SQLAlchemy's `connect` event. SQLAlchemy
  pools SQLite file connections, so each worker keeps its connections open, like Django's
  `CONN_MAX_AGE = None`. Python's `sqlite3` waits up to 5 seconds on a lock, as Django's `timeout`
  does. It issues `BEGIN` right before the first write (the post lookup runs outside the
  transaction), so the transaction takes the write lock as it starts, the effect `IMMEDIATE` has in
  Rails and Django.
- FastAPI's `/docs` and `/openapi.json` stay on, as generated.

## Processes and memory

uvicorn starts its workers with `multiprocessing`'s spawn method, so each one imports the app from
scratch: workers share no copy-on-write pages, unlike a preforked Gunicorn or Puma. `fastapi run`
also imports the app in the parent process to find the `app` object. On this Mac (4 workers, after a
short load): the parent was 107 MB RSS, a `multiprocessing.resource_tracker` process 18 MB, and each
worker 117 to 120 MB. To catch them all on Linux: `pgrep -f "bin/fastapi run|multiprocessing"`.

## Choices to know about

- The SQLite settings above go beyond the docs' tutorial. They match what the Django app has.
- Table names are set to the plan's plural names (`authors`, `posts`, `comments`, `tags`,
  `post_tags`); SQLModel's default would be the class name.
- The seed script creates the tables. The tutorial's `create_db_and_tables` on startup is left out,
  so eight workers don't race to create tables.
- Jinja2 has no `linebreaks` filter, so `main.py` defines one (Django's `linebreaks`, Rails'
  `simple_format`).
- Links use `url_for`, as the FastAPI templates docs show. Starlette's `url_for` builds absolute URLs
  (`http://host/posts/1`), so the HTML is a little longer than the relative links in the Rails and
  Django pages. The visible text of every page matched the Django app's.
- A comment that fails validation gets FastAPI's standard 422 JSON error. Rails and Django re-render
  the form with errors at 422. Blank strings count as missing (`str_strip_whitespace`), like Rails'
  presence check and Django's form fields.
- `page` is `Query(ge=1)`, so `page=0` or `page=x` answers 422. Rails and Django fall back to page 1.
- The redirect is 303 (`status.HTTP_303_SEE_OTHER`, the status FastAPI's docs use after a form
  POST) with an absolute `Location`. Rails and Django answer 302.
