#!/usr/bin/env bash
# -O3 build of a patched clean copy of master 8b26712bad, same configure line as
# opt/ruby-master-fresh (upstream/fresh_master.sh), out of tree in <dir>/build-o3.
# Usage: build_o3.sh <dir under src/> <prefix name under opt/>
set -eu
B=$(cd "$(dirname "$0")/../.." && pwd)
VD=$B/src/$1; PREFIX=$B/opt/$2
BUILD=$VD/build-o3
export PKG_CONFIG_PATH=/opt/homebrew/opt/openssl@3/lib/pkgconfig:/opt/homebrew/opt/libyaml/lib/pkgconfig:/opt/homebrew/opt/libffi/lib/pkgconfig
OPTDIRS=/opt/homebrew/opt/openssl@3:/opt/homebrew/opt/libyaml:/opt/homebrew/opt/libffi:/opt/homebrew/opt/readline:/opt/homebrew/opt/gmp
rm -rf "$BUILD"; mkdir -p "$BUILD"; cd "$BUILD"
P="taskpolicy -b nice -n 19"
$P ../src/configure --prefix="$PREFIX" --enable-yjit --enable-zjit --disable-install-doc \
  --with-opt-dir="$OPTDIRS" --with-baseruby=/opt/homebrew/opt/ruby/bin/ruby > configure.log 2>&1
$P make -j4 > make.log 2>&1
$P make install > install.log 2>&1
echo "built $PREFIX"
