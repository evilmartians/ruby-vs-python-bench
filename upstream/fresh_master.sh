#!/usr/bin/env bash
# Build current ruby/ruby master into opt/ruby-master-fresh and run the Ractor heap reproduction on it.
set -eu; cd "$(dirname "$0")/.."
B=$PWD; SRC=src/ruby-fresh; PREFIX=$B/opt/ruby-master-fresh
rm -rf "$SRC"; git clone --depth 1 https://github.com/ruby/ruby.git "$SRC"
cd "$SRC"
export PKG_CONFIG_PATH=/opt/homebrew/opt/openssl@3/lib/pkgconfig:/opt/homebrew/opt/libyaml/lib/pkgconfig:/opt/homebrew/opt/libffi/lib/pkgconfig
./autogen.sh
./configure --prefix="$PREFIX" --enable-yjit --enable-zjit --disable-install-doc \
  --with-opt-dir=/opt/homebrew/opt/openssl@3:/opt/homebrew/opt/libyaml:/opt/homebrew/opt/libffi:/opt/homebrew/opt/readline:/opt/homebrew/opt/gmp \
  --with-baseruby=/opt/homebrew/opt/ruby/bin/ruby
make -j10 && make install
cd "$B"
# Wait for the Ractor memory rerun, so the timings below run on a quiet machine.
while pgrep -f "bench/mem_run.py" >/dev/null || ! grep -q "mem-ractor-heap exit" logs/all.log; do sleep 15; done
R=$PREFIX/bin/ruby
for i in 1 2; do
  $R upstream/ractor_heap_repro.rb thread
  $R upstream/ractor_heap_repro.rb ractor | tail -1
  RUBY_GC_RACTOR_HEAP_INIT_BYTES=2621440 $R upstream/ractor_heap_repro.rb ractor | tail -1 | sed 's/^/RUBY_GC_RACTOR_HEAP_INIT_BYTES=2621440 /'
done
