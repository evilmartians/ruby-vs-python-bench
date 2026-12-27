#!/bin/bash
# Memory of a fresh process at each layer: interpreter, framework, app. Prints rollup lines.
F=/data/fw; A=$F/apps
export SECRET_KEY_BASE=$(cat $F/secret) DJANGO_SECRET_KEY=$(cat $F/secret)
RB_MEASURE='def __m(tag); r = File.read("/proc/self/smaps_rollup"); g = ->(k){ r[/^#{k}:\s+(\d+)/, 1].to_i / 1024.0 }; s = GC.stat; printf("%-34s rss=%6.1f pss=%6.1f uss=%6.1f anon=%6.1f | gc_pages=%d live_slots=%d yjit=%s feats=%d\n", tag, g["Rss"], g["Pss"], g["Private_Clean"] + g["Private_Dirty"], g["Anonymous"], s[:heap_allocated_pages], s[:heap_live_slots], (defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled?).inspect, $LOADED_FEATURES.size); end'
PY_MEASURE='exec(open("/data/fw/memprobe/m.py").read())'
if [ "${SKIPRUBY:-0}" != 1 ]; then for build in o3; do
  export PATH=$F/../r41/opt/$build/bin:$PATH GEM_HOME=$F/gems GEM_PATH=$F/gems RAILS_ENV=production BUNDLE_GEMFILE=$A/rails_blog/Gemfile
  cd $A/rails_blog
  for r in 1 2; do
    echo "--- ruby $build round $r"
    ruby -e "$RB_MEASURE; __m('ruby bare')"
    ruby -e "$RB_MEASURE; require 'bundler/setup'; __m('ruby + bundler/setup')"
    ruby -e "$RB_MEASURE; require 'bundler/setup'; require 'rails/all'; __m('ruby + require rails/all')"
    ruby -e "$RB_MEASURE; require './config/environment'; __m('app booted (eager_load, YJIT on)'); GC.start; __m('  + GC.start'); GC.compact; __m('  + GC.compact')"
    ruby -e "$RB_MEASURE; class << RubyVM::YJIT; def enable(**) = false; end; require './config/environment'; __m('app booted (eager_load, YJIT off)')"
    ruby -e "$RB_MEASURE; require './config/environment'; Process.warmup; __m('app booted + Process.warmup')"
  done
done; fi
cd $A/django_blog; P=$F/venv/bin/python
for r in 1 2; do
  echo "--- python round $r"
  $P -c "$PY_MEASURE
__m('python bare (venv)')"
  $P -c "$PY_MEASURE
import os; os.environ.setdefault('DJANGO_SETTINGS_MODULE','blogsite.settings'); import django; __m('python + import django'); django.setup(); __m('python + django.setup()')"
  $P -c "$PY_MEASURE
import os; os.environ.setdefault('DJANGO_SETTINGS_MODULE','blogsite.settings')
import gunicorn.app.wsgiapp, gunicorn.workers.sync
from blogsite.wsgi import application
__m('gunicorn+wsgi app loaded')
from django.urls import get_resolver; get_resolver().url_patterns
import blog.views
__m('  + urlconf + views imported')
from django.test import Client
c = Client(HTTP_HOST='localhost')
for p in ['/posts?page=1', '/posts/1', '/api/posts?page=1']: c.get(p)
__m('  + 3 requests (templates compiled)')
import gc; gc.collect(); __m('  + gc.collect()')"
  DJANGO_TEMPLATES=jinja2 $P -c "$PY_MEASURE
import os; os.environ.setdefault('DJANGO_SETTINGS_MODULE','blogsite.settings')
import gunicorn.app.wsgiapp, gunicorn.workers.sync
from blogsite.wsgi import application
from django.test import Client
c = Client(HTTP_HOST='localhost')
for p in ['/posts?page=1', '/posts/1', '/api/posts?page=1']: c.get(p)
__m('jinja2: app + 3 requests')"
done
