# roda_blog

The blog from `../PLAN.md`, written in Roda the way Jeremy Evans' roda-sequel-stack template sets an app
up: Roda with Sequel models, Sequel migrations, the render plugin with Erubi templates and a layout,
route_csrf, the sessions plugin with its secret from the environment, and Puma. It exists for a memory and
throughput comparison against FastAPI, Rails (`../rails_blog`) and Django (`../django_blog`).

Versions (latest on rubygems.org, December 28, 2026): roda 3.111.0, sequel 5.111.1, sqlite3 2.12.0,
tilt 2.10.0, erubi 1.13.1, puma 8.2.1, rack 3.2.9, rack-unreloader 2.1.0. `Gemfile.lock` pins them and
carries the precompiled sqlite3 platforms, as the Rails lockfile does.

## Install, migrate, seed, serve

```sh
cd research/frameworks/roda_blog
bundle install                       # with GEM_HOME or BUNDLE_PATH set as you like
bundle exec rake prod_up             # creates db/production.sqlite3 from migrate/
bundle exec rake prod_seed           # loads ../seed/seed.json (SEED_JSON overrides the path)
# or both at once, deleting any old database first:
bundle exec rake prod_reset

RACK_ENV=production RODA_BLOG_SESSION_SECRET=$(openssl rand -hex 64) \
  WEB_CONCURRENCY=0 MAX_THREADS=3 \
  bundle exec puma -C config/puma.rb -b tcp://127.0.0.1:9292 >> log/production.log 2>&1
```

Environment variables:

| Variable | Meaning | Default |
|---|---|---|
| `RACK_ENV` | `production` for the benchmark | `production` under Puma (set in `config/puma.rb`) |
| `RODA_BLOG_SESSION_SECRET` | cookie session secret, at least 64 bytes; required in production | none |
| `WEB_CONCURRENCY` | Puma worker processes; 0 is single mode | 0 |
| `MAX_THREADS` | threads per process (min = max, like the Rails app) | 3 |
| `PORT` | port when no `-b` is given | 9292 |
| `RODA_BLOG_DATABASE_URL` | Sequel URL | `sqlite://<app>/db/<RACK_ENV>.sqlite3` |
| `SEED_JSON` | seed file for `seed.rb` | `../seed/seed.json` |

`WEB_CONCURRENCY` and `MAX_THREADS` are Puma's own names; `config/puma.rb` reads them so the defaults are
visible. With more than one worker Puma preloads the app, so `config/puma.rb` disconnects Sequel before
forking, as Sequel's docs advise for forking servers.

## Endpoints and database work

`GET /posts?page=N`, `GET /posts/:id`, `GET /api/posts?page=N`, `POST /posts/:id/comments`, as the plan
defines them. Query counts, read from the Sequel log and from the Rails app's debug log on the same seed:

| Endpoint | Roda | Rails | Statements |
|---|---|---|---|
| index | 5 | 5 | count, posts, authors, post_tags, tags |
| show | 5 | 5 | post, author, post_tags, tags, 20 newest comments |
| JSON | 4 | 4 | posts, authors, post_tags, tags |
| POST | 3 | 3 | post, then `BEGIN IMMEDIATE`, insert, counter update, `COMMIT` |

The SQL matches statement for statement. Sequel inlines literal values; Rails binds parameters to cached
prepared statements. Each is its library's default.

`GET /api/posts` returns byte-identical JSON to the Rails app on pages 1, 2, 40, 80 and 81. Against Django
the parsed JSON is equal on the same pages and the bytes differ, as they do between Rails and Django:
Python's encoder puts a space after `:` and `,` and escapes the excerpt's `…` as `…`. The index and
show HTML carry the same posts, titles, authors, dates, tags, comment counts and comments as the Rails app
(checked on index pages 1, 2, 40 and posts 2, 77, 500).

## CSRF, for load.lua

The show page carries `<input type="hidden" name="_csrf" value="...">`. The POST body is
`_csrf=<token>&author_name=...&body=...`, form-encoded, with the token URL-encoded (it is base64 with `+`
and `/`). route_csrf ties each token to its path and method, like Rails' per-form tokens, so a token
scraped from `/posts/1` is valid only for `POST /posts/1/comments`. The token is checked against a secret
in the session, so the POST must send the cookie `_RodaBlog.session` (encrypted, set by the GET of the
show page). A missing or wrong token answers 400; a failed validation 422; success 303 to `/posts/:id`.

## Logging

The template's `common_logger` plugin writes one access-log line per request to stderr in production; run
Puma with stdout and stderr redirected to `log/production.log`. Rails' default production logging writes
about three lines per request at info level to stdout, which fw.sh redirects to the same kind of file.
Roda has no request logging closer to Rails' than this, and turning it off would leave Rails as the only
app that logs.

## Choices, and where they leave the template or plain Sequel idiom

- **Tags go through a `PostTag` model** (`one_to_many :post_tags`, eager loaded as `post_tags: :tag`),
  the shape of Rails' `has_many :tags, through: :post_tags`. That gives Rails' two queries for tags. A
  Sequel developer would usually write `many_to_many :tags`, whose eager loader joins `post_tags` and
  `tags` in one query: index 4, show 4, JSON 3. We kept the Rails count so the database work matches.
- **Show eager loads with `.all.first`.** Sequel runs eager loading in `#all`; `#first` would load the
  author, the post_tags and each tag lazily (7 queries).
- **The counter cache is an `after_create` hook** on `Comment`. Sequel has no counter cache option. The
  update runs inside the save's transaction, as Rails' counter cache does.
- **Redirects are 303**, through Roda's `status_303` plugin. The Rails and Django apps answer 302.
- **SQLite settings are Rails 8's defaults**: WAL, `synchronous=NORMAL`, 128 MB mmap, 64 MB journal size
  limit, `cache_size=2000`, a 5 s busy timeout and `IMMEDIATE` transactions, set in `db.rb`. The Django
  app was given the same. Sequel's own defaults are SQLite's: rollback journal, `synchronous=FULL`,
  deferred transactions.
- **Times are UTC** (`Sequel.default_timezone = :utc`), the Rails and Django default.
- **Left out of the template**: the assets plugin and sassc (one static stylesheet served by the `public`
  plugin), sequel_pg (SQLite here), the flash plugin (the Rails app shows no flash, and the template layout
  reads the flash on every page, which decodes the session), refrigerator (off by default in the
  template), the test gems and specs. The template's other plugins and settings stay: default security
  headers, Content-Security-Policy, fixed-locals templates, frozen app and models in production,
  `Tilt.finalize!`, and YJIT enabled in `config.ru` (Rails 8 enables it too).
- **No Bootsnap.** Roda apps don't use it; the Rails app has it from `rails new`.
- **The form is plain HTML**, without Forme. Field names are `author_name` and `body`, as in the Django app.
- **Schema follows the plan**, like the Django app: `comments.created_at` is the only timestamp. The Rails
  tables also carry `created_at` and `updated_at`.
- `/` redirects to `/posts`, where Rails and Django render the index. HEAD requests get 404, since the
  template does not load the `head` plugin. Neither is in the benchmark.

## Testing locally on macOS: Puma workers are slow there

On macOS, `localtime` in a forked process is about 180 times slower than in the parent (0.36 µs against
64 µs per call, on Ruby 4.0.5 and on 4.1.0dev alike), which looks like the system's time zone handling
after fork. Sequel converts each datetime column through `Time.parse`, so in Puma cluster mode on a Mac an
index request takes about 14 ms against 0.8 ms in single mode. `TZ=UTC` halves the gap. The Rails app
runs as fast in two workers as in single mode on the same Mac, so its time parsing must avoid the call. Linux (glibc) caches the zone, but compare
single mode against one worker on the benchmark machine before trusting cluster numbers.
