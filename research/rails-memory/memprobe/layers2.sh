#!/bin/bash
F=/data/fw; A=$F/apps
export SECRET_KEY_BASE=$(cat $F/secret)
export PATH=$F/../r41/opt/o3/bin:$PATH GEM_HOME=$F/gems GEM_PATH=$F/gems RAILS_ENV=production BUNDLE_GEMFILE=$A/rails_blog/Gemfile
cd $A/rails_blog
M='def __m(tag); require "objspace"; r = File.read("/proc/self/smaps_rollup"); g = ->(k){ r[/^#{k}:\s+(\d+)/, 1].to_i / 1024.0 }; s = GC.stat; printf("%-46s rss=%6.1f uss=%6.1f anon=%6.1f | gc_pages=%d feats=%d iseqs=%d\n", tag, g["Rss"], g["Private_Clean"] + g["Private_Dirty"], g["Anonymous"], s[:heap_allocated_pages], $LOADED_FEATURES.size, ObjectSpace.count_imemo_objects[:imemo_iseq].to_i); end'
REQ='env = ->(p){ Rack::MockRequest.env_for("https://localhost#{p}", "HTTP_HOST" => "localhost") }; 3.times { ["/posts?page=1", "/posts/1", "/api/posts?page=1"].each { |p| s, h, b = Rails.application.call(env.(p)); b.close if b.respond_to?(:close) } }'
for r in 1 2; do
  echo "--- round $r"
  ruby -e "$M; require 'bundler/setup'; require 'rails'; require 'active_record/railtie'; require 'action_controller/railtie'; require 'action_view/railtie'; __m('rails + AR/AC/AV railties only')"
  ruby -e "$M; require 'bundler/setup'; require 'rails/all'; __m('rails/all')"
  ruby -e "$M; require 'bundler/setup'; require 'rails/all'; Bundler.require(:default, :production); __m('rails/all + Bundler.require (gems)')"
  ruby -e "$M; require './config/application'; Rails.application.config.eager_load = false; Rails.application.initialize!; __m('app initialized, eager_load=false'); $REQ; __m('  + 9 requests (lazy autoload)'); GC.start; __m('  + GC.start')"
  ruby -e "$M; require './config/environment'; __m('app initialized, eager_load=true'); $REQ; __m('  + 9 requests'); GC.start; __m('  + GC.start')"
  ruby -e "$M; class << RubyVM::YJIT; def enable(**) = false; end; require './config/environment'; __m('eager, YJIT off'); $REQ; __m('  + 9 requests (YJIT off)')"
done 2>&1 | grep -v vips
