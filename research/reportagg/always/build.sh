#!/usr/bin/env bash
# Array#count and #sum defined in Ruby unconditionally (outside with_jit), on top of the same
# proposed-core patches 1 and 3. Copy of ../core/build.sh, -O3 only, same configure line.
# Usage: build.sh a   -> src (src/ruby-countsum-always), opt/ruby-master-countsum-always
#        build.sh b   -> src-b (src/ruby-countsum-always-b), opt/ruby-master-countsum-always-b
#        build.sh c   -> src-c (src/ruby-count-always: count only), opt/ruby-master-count-always
set -eu
V=$1; shift || true
B=$(cd "$(dirname "$0")/../../.." && pwd)
RD=$B/research/reportagg/always
case $V in
  a) BUILD=$RD/build-a; SRC=../src; PREFIX=$B/opt/ruby-master-countsum-always ;;
  b) BUILD=$RD/build-b; SRC=../src-b; PREFIX=$B/opt/ruby-master-countsum-always-b ;;
  c) BUILD=$RD/build-c; SRC=../src-c; PREFIX=$B/opt/ruby-master-count-always ;;
  *) echo "unknown variant $V"; exit 2 ;;
esac
export PKG_CONFIG_PATH=/opt/homebrew/opt/openssl@3/lib/pkgconfig:/opt/homebrew/opt/libyaml/lib/pkgconfig:/opt/homebrew/opt/libffi/lib/pkgconfig
OPT="-O3 -fno-fast-math"
OPTDIRS=/opt/homebrew/opt/openssl@3:/opt/homebrew/opt/libyaml:/opt/homebrew/opt/libffi:/opt/homebrew/opt/readline:/opt/homebrew/opt/gmp
RUN="taskpolicy -b nice -n 19"
rm -rf "$BUILD"; mkdir -p "$BUILD"; cd "$BUILD"
$RUN $SRC/configure --prefix="$PREFIX" --enable-yjit --enable-zjit --disable-install-doc \
  --with-opt-dir="$OPTDIRS" \
  --with-baseruby=/opt/homebrew/opt/ruby/bin/ruby \
  optflags="$OPT" "$@" > configure.log 2>&1
$RUN make -j4 > make.log 2>&1
$RUN make install > install.log 2>&1
echo "built $PREFIX"
