# Stacks and starters

Each app starts from these commands and libraries, fixed before the first run. Versions are pinned on the
pilot day and recorded here; every run of the study uses the same versions. A practitioner of each stack
reviews the starter before the pilot and can propose a better one until then.

All stacks use SQLite. Each starter ships with a `setup` command (create the database and run migrations)
and a `start` command (serve on port 3000), which the harness runs.

## Core

### Rails (Ruby 4.1)

- `rails new tasks` with its defaults: SQLite, Hotwire, Propshaft, import maps, Solid Queue, Solid Cable.
- Sign-in: the starter adds nothing; `bin/rails generate authentication` is available to the agent like
  any other generator.
- Tests: Minitest, as generated.
- `setup`: `bin/setup --skip-server`. `start`: `bin/rails server -p 3000`.

### Django (Python 3.15)

- `django-admin startproject tasks` and one app, with its defaults: SQLite, the template engine,
  `django.contrib.auth`, sessions and CSRF middleware.
- Background jobs: Django's tasks framework, with the database backend
  if the pinned Django version ships it, otherwise the agent may add a library. Recorded on the pilot day.
- Tests: Django's test runner, as generated.
- `setup`: `python manage.py migrate`. `start`: `python manage.py runserver 3000` for development runs.

### Next.js (TypeScript)

- `create-next-app` with its defaults (App Router, TypeScript, ESLint, Tailwind), plus Prisma with SQLite
  and Auth.js with the credentials provider, a common combination in starter guides. The Next.js reviewer may change it before the pilot.
- Background jobs and live updates: no library in the starter; the agent picks one, as a team would.
- Tests: none in the starter; the agent may add Vitest.
- `setup`: `npx prisma migrate deploy`. `start`: `npm run dev -- -p 3000`.

### Go

- `net/http` with Go's routing patterns, `html/template`, sqlc for queries, goose for migrations,
  `modernc.org/sqlite` (no cgo), and justinas/nosurf for CSRF: a common standard-library setup, close to
  the one in Alex Edwards' *Let's Go*. The Go reviewer may change it before the pilot.
- Sessions: alexedwards/scs.
- Tests: `go test`, with `net/http/httptest`.
- `setup`: `goose up`. `start`: `go run ./cmd/web`.

## Optional

### Rust (Axum)

- Axum, Askama templates, SQLx with SQLite and its migrations, tower-sessions, and axum-csrf (or the
  current equivalent on the pilot day).
- Tests: `cargo test`.
- `setup`: `sqlx migrate run`. `start`: `cargo run`.

### FastAPI, Roda

Added only if the budget allows after the core runs. Starters to be written and reviewed the same way.

## Same for every stack

- The agent may add any library, as a team would. Every addition shows up in the diff and is reported.
- The starter commit, the lockfile and the toolchain version are part of the published baseline.
- Each app runs in the same container image with every stack's toolchain installed, so install time and
  network access are the same everywhere.
