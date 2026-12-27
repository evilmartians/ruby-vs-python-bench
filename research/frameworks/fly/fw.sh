#!/bin/bash
# Rails vs Django on the Fly bench machine. Usage: fw.sh setup | python | prepare | serve <config> | stop | tokens <port> <kind> | single [rounds]
# Ruby comes from the 4.1.0 builds of research/fly-pgo/vm.sh (RUN=r41): /data/r41/opt/{o3,pgo-lto}.
set -euo pipefail
D=/data; F=$D/fw; APPS=$F/apps; OUT=$F/out; GEMS=$F/gems; PY=$F/py; VENV=$F/venv
PYVER=3.15.3
mkdir -p $OUT
log() { echo "$(date -u '+%F %T') $*" | tee -a $OUT/progress.txt; }

ruby_env() { # build
  export PATH=$D/r41/opt/$1/bin:$PATH GEM_HOME=$GEMS GEM_PATH=$GEMS RAILS_ENV=production BUNDLE_GEMFILE=$APPS/rails_blog/Gemfile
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

prepare() {
  export SECRET_KEY_BASE=$(cat $F/secret) DJANGO_SECRET_KEY=$(cat $F/secret)
  [ -f $APPS/seed/seed.json ] || $PY/bin/python3 $APPS/seed/make_seed.py $APPS/seed/seed.json
  ruby_env o3
  (cd $APPS/rails_blog && gem install bundler --conservative -q > /dev/null && bundle install -j8 > $OUT/bundle.log 2>&1 \
    && rm -f storage/production*.sqlite3* && bin/rails db:prepare > $OUT/rails-db.log 2>&1 && bin/rails assets:precompile > /dev/null 2>&1 \
    && cp storage/production.sqlite3 storage/pristine.sqlite3)
  log "rails: $(cd $APPS/rails_blog && bin/rails runner 'puts [RUBY_DESCRIPTION, "Rails #{Rails.version}", "YJIT #{RubyVM::YJIT.enabled?}", "sqlite #{SQLite3::SQLITE_VERSION}", "puma #{Puma::Const::VERSION}", "#{Post.count} posts #{Comment.count} comments"].join("; ")')"
  [ -d $VENV ] || $PY/bin/python3 -m venv $VENV
  $VENV/bin/pip install -q "Django==6.1.4" "gunicorn==27.0.1" "Jinja2==3.1.6" > $OUT/pip.log 2>&1
  (cd $APPS/django_blog && rm -f db.sqlite3* && $VENV/bin/python manage.py migrate -v0 && $VENV/bin/python manage.py load_seed > /dev/null \
    && $VENV/bin/python manage.py collectstatic --noinput -v0 && cp db.sqlite3 pristine.sqlite3)
  log "django: $(cd $APPS/django_blog && $VENV/bin/python -c 'import sys, sqlite3, django, gunicorn; print(sys.version.split()[0], "Django", django.get_version(), "gunicorn", gunicorn.__version__, "sqlite", sqlite3.sqlite_version)')"
}

reset_db() {
  (cd $APPS/rails_blog/storage && rm -f production.sqlite3-wal production.sqlite3-shm && cp pristine.sqlite3 production.sqlite3)
  (cd $APPS/django_blog && rm -f db.sqlite3-wal db.sqlite3-shm && cp pristine.sqlite3 db.sqlite3)
}

stop() {
  pkill -f "puma .*rails_blog" 2>/dev/null || true; pkill -f "puma: cluster worker" 2>/dev/null || true; pkill -f "puma [0-9]" 2>/dev/null || true
  pkill -f "gunicorn blogsite.wsgi" 2>/dev/null || true
  sleep 2
}

# Configs: rails-<build>-<workers>x<threads> (port 3000), django-sync-<workers>, django-gthread-<workers>x<threads> (port 8000).
serve() {
  stop; reset_db
  local c=$1 cpus=${CPUS:-0-$(($(nproc) - 1))}
  export SECRET_KEY_BASE=$(cat $F/secret) DJANGO_SECRET_KEY=$(cat $F/secret)
  # rails-<build>-<w>x<t>[-preload]; django-[jinja-]sync-<w>; django-[jinja-]gthread-<w>x<t>
  local preload=""; [[ $c == *-preload ]] && { preload=--preload; c=${c%-preload}; }
  if [[ $c == django-jinja-* ]]; then export DJANGO_TEMPLATES=jinja2; c=django-${c#django-jinja-}; else unset DJANGO_TEMPLATES; fi
  case $c in
    rails-*)
      local build=${c#rails-}; local wt=${build##*-}; build=${build%-*}; local w=${wt%x*} t=${wt#*x}
      ruby_env $build
      mkdir -p $APPS/rails_blog/log $APPS/rails_blog/tmp && cd $APPS/rails_blog && WEB_CONCURRENCY=$w RAILS_MAX_THREADS=$t setsid -f taskset -c $cpus bundle exec puma -C config/puma.rb $preload -b 'tcp://[::]:3000' >> log/production.log 2>&1 < /dev/null
      local port=3000 ;;
    django-sync-*)
      cd $APPS/django_blog && setsid -f taskset -c $cpus $VENV/bin/gunicorn blogsite.wsgi -w ${c##*-} -b '[::]:8000' >> $OUT/gunicorn.log 2>&1 < /dev/null
      local port=8000 ;;
    django-gthread-*)
      local wt=${c##*-}
      cd $APPS/django_blog && setsid -f taskset -c $cpus $VENV/bin/gunicorn blogsite.wsgi -k gthread -w ${wt%x*} --threads ${wt#*x} -b '[::]:8000' >> $OUT/gunicorn.log 2>&1 < /dev/null
      local port=8000 ;;
  esac
  for i in $(seq 60); do curl -fs -m 5 -o /dev/null localhost:$port/posts/1 && break; sleep 1; done
  echo $port
}

tokens() { # port kind -> prints COOKIE and TOKEN lines for load.lua
  local jar=$(mktemp) page
  page=$(curl -fs -c $jar localhost:$1/posts/1)
  if [ $2 = rails ]; then
    echo "TOKEN=$(echo "$page" | grep -o 'name="authenticity_token" value="[^"]*"' | sed 's/.*value="//;s/"$//' | $PY/bin/python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.stdin.read().strip(), safe=""))')"
  else
    echo "TOKEN=$(echo "$page" | grep -o 'name="csrfmiddlewaretoken" value="[^"]*"' | sed 's/.*value="//;s/"$//')"
  fi
  echo "COOKIE=$(awk '{ sub(/^#HttpOnly_/, "") } !/^#/ && NF >= 7 { printf "%s%s=%s", sep, $6, $7; sep="; " }' $jar)"
  rm -f $jar
}

rss() { # per-process RSS (MB), then totals of RSS and PSS (PSS splits pages shared between forked workers)
  local pids; pids=$(pgrep -f "puma|gunicorn blogsite" | tr '\n' ' ')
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
