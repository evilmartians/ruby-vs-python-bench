#!/usr/bin/env bash
# PGO+ThinLTO build of a patched copy of master 8b26712bad, same flags and same profile
# (src/ruby-variants/pgo.profdata) as src/ruby-variants/build.sh's "pgo" variant.
# The tree layout (<dir>/src next to <dir>/build-pgo) keeps the relative source paths the
# profile was recorded with. Functions the patch changed lose their profile (hash mismatch).
# Usage: build_pgo.sh <dir under src/> <prefix name under opt/>
set -eu
B=$(cd "$(dirname "$0")/../.." && pwd)
VD=$B/src/$1; PREFIX=$B/opt/$2; PROF=$B/src/ruby-variants/pgo.profdata
BUILD=$VD/build-pgo
export PKG_CONFIG_PATH=/opt/homebrew/opt/openssl@3/lib/pkgconfig:/opt/homebrew/opt/libyaml/lib/pkgconfig:/opt/homebrew/opt/libffi/lib/pkgconfig
OPT="-O3 -fno-fast-math"
CF="-flto=thin -fprofile-instr-use=$PROF -Wno-profile-instr-unprofiled -Wno-profile-instr-out-of-date -Wno-backend-plugin"
LF="-flto=thin -Wl,-export_dynamic -Wl,-cache_path_lto,$VD/ltocache -fprofile-instr-use=$PROF"
OPTDIRS=/opt/homebrew/opt/openssl@3:/opt/homebrew/opt/libyaml:/opt/homebrew/opt/libffi:/opt/homebrew/opt/readline:/opt/homebrew/opt/gmp
rm -rf "$BUILD"; mkdir -p "$BUILD"; cd "$BUILD"
P="taskpolicy -b nice -n 19"
$P ../src/configure --prefix="$PREFIX" --enable-yjit --enable-zjit --disable-install-doc \
  --with-opt-dir="$OPTDIRS" --with-baseruby=/opt/homebrew/opt/ruby/bin/ruby \
  optflags="$OPT $CF" LDFLAGS="$LF" rb_cv_symbol_prefix=_ > configure.log 2>&1
export LLVM_PROFILE_FILE=$BUILD/buildtime-prof/%4m.profraw
$P make -j4 > make.log 2>&1
$P make install > install.log 2>&1
echo "built $PREFIX"
