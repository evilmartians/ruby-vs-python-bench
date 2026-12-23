# PGO on a real Rails app: sfrubycom-rails

Question: how much faster does the sfrubycom Rails app run on a PGO+LTO build of the Ruby it
deploys with, against a default build of the same Ruby?

## Setup (done December 23, 2026)

- Ruby source: `src/ruby-4.0.10` from `ruby-4.0.10.tar.gz` (cache.ruby-lang.org, sha256
  b53eef3371fa5d3e3b74340edcd015f06d5d8853968d4e539a5264fce41ed9f1). The app's `.ruby-version` and
  Dockerfile both say 4.0.10; production is the official `ruby:4.0.10-slim` image (default `-O3`
  build) with jemalloc by `LD_PRELOAD`.
- App: `app/`, a clone of `~/Projects/sfrubycom-rails` at local `main` (b703d35), with the local
  development data copied into `app/db/development/`. Gitignored: it holds real data. Never commit
  it, never touch `~/Projects/sfrubycom-rails` or its worktrees (other sessions work there).

## Builds (same source, same configure options, same compiler)

1. `build-default`: `./configure --prefix=$PWD/../opt-default` with the options the official image
   uses that matter here (`--enable-yjit`, Homebrew openssl/libyaml/libffi via `--with-opt-dir`),
   default `-O3`. This is what the app runs in production.
2. `build-pgo`: the recipe in `../build.md` (instrumented build with `-fprofile-instr-generate`,
   training on Ruby's own `make btest` + `test-all`, `llvm-profdata merge`, rebuild with
   `-fprofile-instr-use` and ThinLTO, `rb_cv_symbol_prefix=_` for the macOS LTO configure bug).
   Training uses Ruby's test suite only, never the app, so the result says what a generic PGO Ruby
   would give any app.
3. Optional, if time: `build-lto` (ThinLTO only) to split LTO's share from PGO's, and a PGO build
   trained on the app's own requests, as an upper bound, reported separately.

`bundle install` once per build into its own `BUNDLE_PATH` (native extensions differ per build).

## Workload

`bench_app.rb`, in-process, no network: boot the app with `RAILS_ENV=production`
(`SECRET_KEY_BASE_DUMMY=1`, the data copy as the production database, assets precompiled once) and
call `Rails.application.call` with `Rack::MockRequest.env_for` on every public GET page:
`/ /jobs /videos /news /2026 /schedule-2025 /speakers-2025 /sponsors-2025 /sponsor-2026
/sponsor-2027 /startups /photos /about /contact /host /scholarship /cc /llms.txt /llms-full.txt
/index.md /sitemap.xml /news/rss.xml`. Check every page returns 200 with the same body length on
both builds (allowing for CSRF tokens). One iteration = every page once. 20 warm-up + 50 measured
iterations per process; report per-page and total median.

Secondary, if `oha` or `wrk` is installed: Puma in production mode, 1 worker, 5 threads, a fixed
request mix, requests per second and p50/p99.

## Runs

Modes: YJIT (production: Rails enables YJIT by default) and interpreter. jemalloc injected with
`DYLD_INSERT_LIBRARIES` in both builds as a third pair, if time. 3 processes per build and mode,
builds alternated, quiet gate (1-min load < 3 on 3 checks 20 s apart) before each, `uptime`
recorded.

## Rules

Start only after `../patch-bench/out/headline-rest/progress.txt` says `done` (that run needs the
machine). Outputs to `out/`. Stop only processes you started. Do not commit the app or its data;
scripts, PLAN.md, NOTES.md and summary outputs may be committed.
