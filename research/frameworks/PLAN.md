# Rails against Django: the same app, each built the default way

Question: on the same small web app, built the way each framework's guides build it and run the way
each one runs in production, which serves more requests per second on one machine, and at what
latency?

This is the step after the micro benchmarks (Are We Fast Yet) and the stdlib web workloads
(`web/`): the code a team actually ships, with its framework, ORM, templates and server. It compares
frameworks as well as languages, and the write-up says so.

## Versions (released, December 25, 2026)

- Ruby 4.1.0 (released today), Rails 8.1.4.1, Puma from the generated Gemfile, sqlite3 gem.
- Python 3.15.3, Django 6.1.4 (supports 3.12 to 3.15), Gunicorn 27.0.1.

Builds, each as its release ships, plus the equal-build comparison:

| Build | How | Why |
|---|---|---|
| Python 3.15.3 | `--enable-optimizations --with-lto` (PGO+LTO), JIT off (its default) | python.org installers and the official Docker images build this way |
| Ruby 4.1.0 default | `-O3`, `--enable-yjit`, YJIT on (Rails 8 turns it on) | the official Docker `ruby` image builds this way |
| Ruby 4.1.0 PGO | PGO+ThinLTO, `research/build.md` recipe, trained on Ruby's own tests | the same build effort Python gets |

Same clang, same machine (M2 Pro, mains power), same SQLite (the system library each language links
is recorded; if they differ, we note the versions).

## The app: a blog

Schema, identical in both (each framework's migrations create it): `authors` (name, email, bio),
`posts` (author, title, slug, body, published_at, comments_count), `comments` (post, author name,
body, created_at), `tags` and `post_tags`. Seed data from the same deterministic generator, written
once to a SQL file both load: 50 authors, 2,000 posts, 20,000 comments, 30 tags, 3 tags per post.

Endpoints:

1. `GET /posts?page=N`: 25 posts per page, newest first, each with its author's name, tags,
   comment count, an excerpt and a formatted date, rendered with the app layout and a partial per row.
2. `GET /posts/:id`: the post, its author, its 20 newest comments, and a new-comment form with a CSRF
   token.
3. `GET /api/posts?page=N`: the same 25 posts as JSON (id, title, slug, excerpt, published_at,
   author name, tag names, comments_count). Both apps return byte-identical JSON for the same page.
4. `POST /posts/:id/comments`: CSRF check, validation (author name and body present, body at most
   2,000 characters), insert, counter update, redirect 303 to the post.

## Rules

- **Generated, then idiomatic.** Start from `rails new` and `django-admin startproject` with their
  defaults. Write what each framework's guides show: Rails scaffold-style controllers, ERB, partials,
  `includes`, `counter_cache`; Django class-based or function views as the tutorial writes them,
  templates, `select_related`/`prefetch_related`. No caching layers, no hand-written SQL, no
  framework-specific speed tricks.
- **Same database work.** Each endpoint runs the same number of queries in both apps, checked from
  the query logs. Where the idiomatic code differs (Django's `Paginator` issues a `COUNT`), we pick
  what the guides show and match the other side, and write down the choice.
- **Production settings, defaults otherwise.** Rails `RAILS_ENV=production` (eager load, its default
  request logging to STDOUT redirected to a file). Django `DEBUG=False` (cached template loader),
  its default logging. Each app's default middleware stays. Sessions are each framework's default:
  Rails' encrypted cookie store, Django's database-backed sessions (the form page touches them only
  through CSRF: Rails keeps its token in the session, Django in a `csrftoken` cookie).
- **Servers as each framework documents for production.** Puma with the generated `config/puma.rb`
  (3 threads per process); Gunicorn with sync workers (its default), the Django deployment docs'
  example. HTTP/1.1 keep-alive, no proxy in front.
- **Correctness first.** Both apps answer every endpoint with 200 (303 for the POST), the same JSON,
  and HTML carrying the same items. A cross-review by a Rails reviewer and a Django reviewer, each
  reading the other's app, before any timing.

## Measurements

Load generator `oha` on the same machine (recorded; it takes CPU from both alike).

1. **Cost per request**: one server process, one thread, one connection, closed loop, per endpoint.
   20 s warm-up, then 30 s measured, 3 runs, builds and frameworks alternated. Report median
   latency and requests per second.
2. **Whole machine**: processes = performance cores; Puma workers with 3 threads each, Gunicorn
   sync workers. A fixed mix (60% index, 25% show, 10% JSON, 5% POST), concurrency 32 and 64.
   Report requests per second, p50 and p99.
3. Memory: RSS per process after the run.

Quiet gate before each run (1-min load below 4.5 on three checks 20 s apart), `uptime` recorded.

## Out of scope for this round

Postgres, a proxy, async Django (ASGI), Falcon or Roda or other smaller frameworks, Python's
free-threaded build. Each is worth a follow-up row once the base comparison stands.
