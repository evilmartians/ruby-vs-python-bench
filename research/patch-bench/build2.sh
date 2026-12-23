#!/usr/bin/env bash
# Build one Ruby source tree with the configure line of opt/ruby-master-fresh (-O3, YJIT, ZJIT,
# Homebrew OpenSSL 3, GMP, libyaml, libffi) into opt/<name>. Same flags as
# src/ruby-variants/build.sh "o3"; runs on the nice 19, -j6
# so it doesn't take CPU from other work on this machine.
# Usage: build.sh <source dir> <opt name> [extra configure args...]
set -eu
SRC=$(cd "$1" && pwd); NAME=$2; shift 2
B=$(cd "$(dirname "$0")/../.." && pwd)
BUILD=$B/research/patch-bench/build-$NAME
PREFIX=$B/opt/$NAME
export PKG_CONFIG_PATH=/opt/homebrew/opt/openssl@3/lib/pkgconfig:/opt/homebrew/opt/libyaml/lib/pkgconfig:/opt/homebrew/opt/libffi/lib/pkgconfig
OPTDIRS=/opt/homebrew/opt/openssl@3:/opt/homebrew/opt/libyaml:/opt/homebrew/opt/libffi:/opt/homebrew/opt/readline:/opt/homebrew/opt/gmp
RUN="nice -n 19"
[ -x "$SRC/configure" ] || (cd "$SRC" && $RUN ./autogen.sh > /dev/null 2>&1)
rm -rf "$BUILD"; mkdir -p "$BUILD"; cd "$BUILD"
$RUN "$SRC/configure" --prefix="$PREFIX" --enable-yjit --enable-zjit --disable-install-doc \
  --with-opt-dir="$OPTDIRS" --with-baseruby=/opt/homebrew/opt/ruby/bin/ruby \
  optflags="-O3 -fno-fast-math" "$@" > configure.log 2>&1
$RUN make -j6 > make.log 2>&1
$RUN make install > install.log 2>&1
echo "built $PREFIX from $(git -C "$SRC" rev-parse --short HEAD)"
