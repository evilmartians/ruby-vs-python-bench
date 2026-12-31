#!/bin/bash
# Rails vs Django on the Fly bench machine. Usage: fw.sh setup | python | python_plain | prepare | prepare_pyplain | serve <config> | stop | tokens <port> <kind> | single [rounds]
# Ruby comes from the 4.1.0 builds of research/fly-pgo/vm.sh (RUN=r41): /data/r41/opt/{o3,pgo-lto}.
set -euo pipefail
D=/data; F=$D/fw; APPS=$F/apps; OUT=$F/out; GEMS=$F/gems; PY=$F/py; VENV=$F/venv
PYVER=3.15.3
mkdir -p $OUT
log() { echo "$(date -u '+%F %T') $*" | tee -a $OUT/progress.txt; }

ruby_env() { # build; a build of another Ruby version keeps its native gems in $F/gems-<build> (shared lib/*.so would clash)
  local g=$GEMS; [ -d $F/gems-$1 ] && g=$F/gems-$1
  export PATH=$D/r41/opt/$1/bin:$PATH GEM_HOME=$g GEM_PATH=$g RAILS_ENV=production BUNDLE_GEMFILE=$APPS/rails_blog/Gemfile
  # One Bootsnap cache per build: a load-path cache written by one Ruby version breaks boot on another.
  export BOOTSNAP_CACHE_DIR=$APPS/rails_blog/tmp/bootsnap-$1
}

roda_env() { # build
  export PATH=$D/r41/opt/$1/bin:$PATH GEM_HOME=$GEMS GEM_PATH=$GEMS RACK_ENV=production BUNDLE_GEMFILE=$APPS/roda_blog/Gemfile
}

setup() {
  apt-get update -qq && apt-get install -y -qq wrk sqlite3 libsqlite3-dev libssl-dev zlib1g-dev libbz2-dev libreadline-dev libffi-dev liblzma-dev uuid-dev libgdbm-dev libncurses-dev > $OUT/apt.log 2>&1
  [ -f $F/secret ] || openssl rand -hex 64 > $F/secret
  log "setup: $(wrk --version 2>&1 | head -1); $(gcc --version | head -1); sqlite $(sqlite3 --version | cut -d' ' -f1)"
}

python() { # official-image recipe: --enable-optimizations --with-lto (PGO+LTO, GCC)
  cd $F && curl -fsSLO https://www.python.org/ftp/python/$PYVER/Python-$PYVER.tar.xz && tar xf Python-$PYVER.tar.xz
  cd Python-$PYVER && ./configure --prefix=$PY --enable-optimizations --with-lto --enable-option-checking=fatal > $OUT/py-configure.log 2>&1
  make -j"$(nproc)" > $OUT/py-make.log 2>&1 && make install > $OUT/py-install.log 2>&1
  log "python: $($PY/bin/python3 -VV)"
}

python_plain() { # same source, no --enable-optimizations or --with-lto (CPython's own default: -O3, no PGO, no LTO)
  cd $F && [ -f Python-$PYVER.tar.xz ] || curl -fsSLO https://www.python.org/ftp/python/$PYVER/Python-$PYVER.tar.xz
  rm -rf Python-$PYVER-plain && mkdir Python-$PYVER-plain && tar xf Python-$PYVER.tar.xz -C Python-$PYVER-plain --strip-components=1
  cd Python-$PYVER-plain && ./configure --prefix=$F/py-plain --enable-option-checking=fatal > $OUT/pyplain-configure.log 2>&1
  make -j"$(nproc)" > $OUT/pyplain-make.log 2>&1 && make install > $OUT/pyplain-install.log 2>&1
  log "python-plain: $($F/py-plain/bin/python3 -VV); $(grep -o "'CONFIG_ARGS': '[^']*'" $F/py-plain/lib/python3.15/_sysconfigdata_*.py)"
}

prepare_pyplain() { # venvs on the plain build with the same packages; the databases are shared with the PGO venvs
  [ -d $F/venv-plain ] || $F/py-plain/bin/python3 -m venv $F/venv-plain
  $F/venv-plain/bin/pip install -q "Django==6.1.4" "gunicorn==27.0.1" "Jinja2==3.1.6" > $OUT/pip-plain.log 2>&1
  [ -d $F/fvenv-plain ] || $F/py-plain/bin/python3 -m venv $F/fvenv-plain
  $F/fvenv-plain/bin/pip install -q -r $APPS/fastapi_blog/requirements.txt > $OUT/pip-fastapi-plain.log 2>&1
  log "pyplain venvs: $($F/venv-plain/bin/python -c 'import sys, django; print(sys.version.split()[0], "Django", django.get_version())'); $($F/fvenv-plain/bin/python -c 'import fastapi; print("fastapi", fastapi.__version__)')"
}

prepare() {
  export SECRET_KEY_BASE=$(cat $F/secret) DJANGO_SECRET_KEY=$(cat $F/secret)
  [ -f $APPS/seed/seed.json ] || $PY/bin/python3 $APPS/seed/make_seed.py $APPS/seed/seed.json
  ruby_env o3
  (cd $APPS/rails_blog && gem install bundler --conservative -q > /dev/null && bundle install -j8 > $OUT/bundle.log 2>&1 \
    && rm -f storage/production*.sqlite3* && bin/rails db:prepare > $OUT/rails-db.log 2>&1 && bin/rails assets:precompile > /dev/null 2>&1 \
    && cp storage/production.sqlite3 storage/pristine.sqlite3)
  log "rails: $(cd $APPS/rails_blog && bin/rails runner 'puts [RUBY_DESCRIPTION, "Rails #{Rails.version}", "YJIT #{RubyVM::YJIT.enabled?}", "sqlite #{SQLite3::SQLITE_VERSION}", "puma #{Puma::Const::VERSION}", "#{Post.count} posts #{Comment.count} comments"].join("; ")')"
  if [ -d $APPS/roda_blog ]; then
    roda_env o3
    (cd $APPS/roda_blog && bundle install -j8 > $OUT/bundle-roda.log 2>&1 && rm -f db/production.sqlite3* \
      && SEED_JSON=$APPS/seed/seed.json bundle exec rake prod_up > $OUT/roda-db.log 2>&1 && SEED_JSON=$APPS/seed/seed.json bundle exec rake prod_seed >> $OUT/roda-db.log 2>&1 \
      && cp db/production.sqlite3 db/pristine.sqlite3)
    log "roda: $(cd $APPS/roda_blog && bundle exec ruby -e 'require "./models"; require "roda"; require "puma/const"; puts [RUBY_DESCRIPTION, "Roda #{Roda::RodaVersion}", "Sequel #{Sequel::VERSION}", "sqlite #{SQLite3::SQLITE_VERSION}", "puma #{Puma::Const::VERSION}", "#{Post.count} posts #{Comment.count} comments"].join("; ")')"
  fi
  [ -d $VENV ] || $PY/bin/python3 -m venv $VENV
  $VENV/bin/pip install -q "Django==6.1.4" "gunicorn==27.0.1" "Jinja2==3.1.6" > $OUT/pip.log 2>&1
  (cd $APPS/django_blog && rm -f db.sqlite3* && $VENV/bin/python manage.py migrate -v0 && $VENV/bin/python manage.py load_seed > /dev/null \
    && $VENV/bin/python manage.py collectstatic --noinput -v0 && cp db.sqlite3 pristine.sqlite3)
  if [ -d $APPS/fastapi_blog ]; then
    [ -d $F/fvenv ] || $PY/bin/python3 -m venv $F/fvenv
    $F/fvenv/bin/pip install -q -r $APPS/fastapi_blog/requirements.txt > $OUT/pip-fastapi.log 2>&1
    (cd $APPS/fastapi_blog && rm -f blog.db* pristine.db && SEED_JSON=$APPS/seed/seed.json $F/fvenv/bin/python seed.py > /dev/null && cp blog.db pristine.db)
    log "fastapi: $($F/fvenv/bin/python -c 'import sys, sqlite3, fastapi, sqlmodel, sqlalchemy, starlette, pydantic, uvicorn; print(sys.version.split()[0], "fastapi", fastapi.__version__, "sqlmodel", sqlmodel.__version__, "sqlalchemy", sqlalchemy.__version__, "starlette", starlette.__version__, "pydantic", pydantic.__version__, "uvicorn", uvicorn.__version__, "sqlite", sqlite3.sqlite_version)')"
  fi
  log "django: $(cd $APPS/django_blog && $VENV/bin/python -c 'import sys, sqlite3, django, gunicorn; print(sys.version.split()[0], "Django", django.get_version(), "gunicorn", gunicorn.__version__, "sqlite", sqlite3.sqlite_version)')"
}

reset_db() {
  (cd $APPS/rails_blog/storage && rm -f production.sqlite3-wal production.sqlite3-shm && cp pristine.sqlite3 production.sqlite3)
  (cd $APPS/django_blog && rm -f db.sqlite3-wal db.sqlite3-shm && cp pristine.sqlite3 db.sqlite3)
  [ -d $APPS/roda_blog ] && (cd $APPS/roda_blog/db && rm -f production.sqlite3-wal production.sqlite3-shm && cp pristine.sqlite3 production.sqlite3)
  [ -d $APPS/fastapi_blog ] && (cd $APPS/fastapi_blog && rm -f blog.db-wal blog.db-shm && cp pristine.db blog.db)
  true
}

stop() {
  pkill -f "puma .*rails_blog" 2>/dev/null || true; pkill -f "puma: cluster worker" 2>/dev/null || true; pkill -f "puma [0-9]" 2>/dev/null || true; pkill -f "^pitchfork " 2>/dev/null || true
  pkill -f "gunicorn blogsite.wsgi" 2>/dev/null || true
  pkill -f "[b]in/fastapi run" 2>/dev/null || true; pkill -f "[m]ultiprocessing.spawn import spawn_main" 2>/dev/null || true
  pkill -f "[m]ultiprocessing.resource_tracker" 2>/dev/null || true
  sleep 2
}

# Configs: rails-<build>-<workers>x<threads> (port 3000), django-sync-<workers>, django-gthread-<workers>x<threads> (port 8000).
serve() {
  stop; reset_db
  local c=$1 cpus=${CPUS:-0-$(($(nproc) - 1))}
  export SECRET_KEY_BASE=$(cat $F/secret) DJANGO_SECRET_KEY=$(cat $F/secret)
  # rails-<build>-<w>x<t>[-preload]; django-[jinja-]sync-<w>; django-[jinja-]gthread-<w>x<t>
  # suffixes: -preload (Puma), -slim (Rails BLOG_SLIM=1), -pyplain (Python without PGO/LTO),
  #           -warmup (Process.warmup before fork), -refork (Puma fork_worker 1000), -jemalloc (LD_PRELOAD),
  #           -pitchfork (Pitchfork instead of Puma; <w>x<t> threads ignored), -norefork (Pitchfork without reforking),
  #           -nojit (keep Rails from enabling YJIT), -nowarmup (Pitchfork molds skip Process.warmup), -iseqcache (iseqcache.rb instead of Bootsnap, for the lazy-ISeq build)
  local preload="" venv=$VENV fvenv=$F/fvenv je="" server=puma; unset BLOG_SLIM PITCHFORK_NO_WARMUP PUMA_WARMUP PUMA_FORK_WORKER PITCHFORK_REFORK RUBYOPT ISEQ_CACHE DISABLE_BOOTSNAP; local iseqcache="" nojit=""
  while :; do
    case $c in
      *-preload) preload=--preload; c=${c%-preload} ;;
      *-slim)    export BLOG_SLIM=1; c=${c%-slim} ;;
      *-warmup)  export PUMA_WARMUP=1; c=${c%-warmup} ;;
      *-refork)  export PUMA_FORK_WORKER=1000; c=${c%-refork} ;;
      *-iseqcache) iseqcache=1; c=${c%-iseqcache} ;;
      *-pitchfork) server=pitchfork; c=${c%-pitchfork} ;;
      *-norefork) export PITCHFORK_REFORK=0; c=${c%-norefork} ;;
      *-nojit)   nojit=1; c=${c%-nojit} ;;
      *-nowarmup) export PITCHFORK_NO_WARMUP=1; c=${c%-nowarmup} ;;
      *-jemalloc) je=/usr/lib/x86_64-linux-gnu/libjemalloc.so.2; c=${c%-jemalloc} ;;
      *-pyplain) venv=$F/venv-plain; fvenv=$F/fvenv-plain; c=${c%-pyplain} ;;
      *) break ;;
    esac
  done
  if [[ $c == django-jinja-* ]]; then export DJANGO_TEMPLATES=jinja2; c=django-${c#django-jinja-}; else unset DJANGO_TEMPLATES; fi
  case $c in
    rails-*)
      local build=${c#rails-}; local wt=${build##*-}; build=${build%-*}; local w=${wt%x*} t=${wt#*x}
      ruby_env $build
      [ -n "$nojit" ] && export RUBYOPT="-r$F/nojit.rb"
      if [ -n "$iseqcache" ]; then export RUBYOPT="-r$F/iseqcache.rb" ISEQ_CACHE=$F/iseqcache-$build DISABLE_BOOTSNAP=1; fi
      mkdir -p $APPS/rails_blog/log $APPS/rails_blog/tmp && cd $APPS/rails_blog && WEB_CONCURRENCY=$w RAILS_MAX_THREADS=$t LD_PRELOAD=$je setsid -f taskset -c $cpus $( [ $server = pitchfork ] && echo "bundle exec pitchfork -E none -c config/pitchfork.rb config.ru" || echo "bundle exec puma -C config/puma.rb $preload -b tcp://[::]:3000" ) >> log/production.log 2>&1 < /dev/null
      local port=3000 ;;
    django-sync-*)
      cd $APPS/django_blog && setsid -f taskset -c $cpus $venv/bin/gunicorn blogsite.wsgi -w ${c##*-} -b '[::]:8000' >> $OUT/gunicorn.log 2>&1 < /dev/null
      local port=8000 ;;
    roda-*)
      local build=${c#roda-}; local wt=${build##*-}; build=${build%-*}; local w=${wt%x*} t=${wt#*x}
      roda_env $build
      mkdir -p $APPS/roda_blog/log && cd $APPS/roda_blog && RODA_BLOG_SESSION_SECRET=$(cat $F/secret) WEB_CONCURRENCY=$w MAX_THREADS=$t setsid -f taskset -c $cpus bundle exec puma -C config/puma.rb $preload -b 'tcp://[::]:9292' >> log/production.log 2>&1 < /dev/null
      local port=9292 ;;
    fastapi-*)
      cd $APPS/fastapi_blog && CSRF_SECRET_KEY=$(cat $F/secret) setsid -f taskset -c $cpus $fvenv/bin/fastapi run main.py --workers ${c##*-} --host :: --port 8000 >> $OUT/fastapi.log 2>&1 < /dev/null
      local port=8000 ;;
    django-gthread-*)
      local wt=${c##*-}
      cd $APPS/django_blog && setsid -f taskset -c $cpus $venv/bin/gunicorn blogsite.wsgi -k gthread -w ${wt%x*} --threads ${wt#*x} -b '[::]:8000' >> $OUT/gunicorn.log 2>&1 < /dev/null
      local port=8000 ;;
  esac
  for i in $(seq 60); do curl -fs -m 5 -o /dev/null localhost:$port/posts/1 && break; sleep 1; done
  echo $port
}

tokens() { # port kind -> prints COOKIE and TOKEN lines for load.lua
  local jar=$(mktemp) page
  page=$(curl -fs -m 30 -c $jar localhost:$1/posts/1)
  if [ $2 = rails ]; then
    echo "TOKEN=$(echo "$page" | grep -o 'name="authenticity_token" value="[^"]*"' | sed 's/.*value="//;s/"$//' | $PY/bin/python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.stdin.read().strip(), safe=""))')"
  elif [ $2 = roda ]; then
    echo "TOKEN=$(echo "$page" | grep -o 'name="_csrf" value="[^"]*"' | sed 's/.*value="//;s/"$//' | $PY/bin/python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.stdin.read().strip(), safe=""))')"
  elif [ $2 = fastapi ]; then
    echo "TOKEN=$(echo "$page" | grep -o 'name="csrf_token" value="[^"]*"' | sed 's/.*value="//;s/"$//')"
  else
    echo "TOKEN=$(echo "$page" | grep -o 'name="csrfmiddlewaretoken" value="[^"]*"' | sed 's/.*value="//;s/"$//')"
  fi
  echo "COOKIE=$(awk '{ sub(/^#HttpOnly_/, "") } !/^#/ && NF >= 7 { printf "%s%s=%s", sep, $6, $7; sep="; " }' $jar)"
  rm -f $jar
}

rss() { # per-process RSS (MB), then totals of RSS and PSS (PSS splits pages shared between forked workers)
  local pids; pids=$(pgrep -f "puma|^pitchfork |gunicorn blogsite|bin/fastapi run|multiprocessing" | tr '\n' ' ')
  for p in $pids; do awk '/^Rss:/ { r = $2 } /^Pss:/ { s = $2 } END { printf "%.0f/%.0f ", r/1024, s/1024 }' /proc/$p/smaps_rollup 2>/dev/null; done
  for p in $pids; do cat /proc/$p/smaps_rollup 2>/dev/null; done | awk -v n="$(echo $pids | wc -w)" '/^Rss:/ { r += $2 } /^Pss:/ { s += $2 } END { printf "| rss %.0f MB pss %.0f MB in %d processes\n", r/1024, s/1024, n }'
}

quiet() { while awk '{exit !($1 >= 1.5)}' /proc/loadavg; do sleep 20; done; cut -d' ' -f1-3 /proc/loadavg; }

# One process, one thread, one connection, per endpoint. Server on CPUs 0-3, wrk on CPU 6.
single() {
  local rounds=${1:-3} configs=${SINGLE_CONFIGS:-"rails-o3-0x1 rails-pgo-lto-0x1 django-sync-1"}
  for r in $(seq $rounds); do
    local order=$configs; [ $((r % 2)) = 0 ] && order=$(echo $configs | tr ' ' '\n' | tac | tr '\n' ' ')
    for c in $order; do
      local port kind; port=$(CPUS=0-3 serve $c | tail -1); kind=${c%%-*}
      eval "$(tokens $port $kind)"
      for mix in index show api post; do
        MIX=$mix APPKIND=$kind COOKIE=$COOKIE TOKEN=$TOKEN taskset -c 6 wrk -t1 -c1 -d20s -s $F/load.lua http://localhost:$port > /dev/null
        local l; l=$(quiet)
        res=$(MIX=$mix APPKIND=$kind COOKIE=$COOKIE TOKEN=$TOKEN taskset -c 6 wrk -t1 -c1 -d30s --latency -s $F/load.lua http://localhost:$port | grep RESULT)
        log "single $c $mix r$r load $l | $res"
      done
      stop
    done
  done
  log "single done"
}

"$@"
