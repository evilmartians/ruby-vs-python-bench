#!/usr/bin/env bash
# Build Ruby master 8b26712bad plus the merge-ready patches (src/ruby-proposed-core, branch
# "proposed-core") into opt/ruby-master-proposed-core[-<variant>]. Copy of ../build.sh. Same configure line and flags as
# src/ruby-variants/build.sh; builds run on the efficiency cores (taskpolicy -b, nice 19, -j4).
# Usage: build.sh o3 | pgo-gen | pgo
set -eu
V=$1; shift || true
B=$(cd "$(dirname "$0")/../../.." && pwd)
RD=$B/research/reportagg/core
BUILD=$RD/build-$V
case $V in o3) PREFIX=$B/opt/ruby-master-proposed-core ;; *) PREFIX=$B/opt/ruby-master-proposed-core-$V ;; esac
PROF=${PROF:-$RD/pgo.profdata}
export PKG_CONFIG_PATH=/opt/homebrew/opt/openssl@3/lib/pkgconfig:/opt/homebrew/opt/libyaml/lib/pkgconfig:/opt/homebrew/opt/libffi/lib/pkgconfig
OPT="-O3 -fno-fast-math"
LTO_C="-flto=thin"
LTO_L="-flto=thin -Wl,-export_dynamic -Wl,-cache_path_lto,$RD/ltocache-$V"
LTO_ENV="rb_cv_symbol_prefix=_"
CF=""; LF=""; EXTRA=()
OPTDIRS=/opt/homebrew/opt/openssl@3:/opt/homebrew/opt/libyaml:/opt/homebrew/opt/libffi:/opt/homebrew/opt/readline:/opt/homebrew/opt/gmp
case $V in
  o3) ;;
  pgo-gen) CF="-fprofile-instr-generate"; LF="-fprofile-instr-generate" ;;
  pgo) CF="$LTO_C -fprofile-instr-use=$PROF -Wno-profile-instr-unprofiled -Wno-profile-instr-out-of-date -Wno-backend-plugin"
       LF="$LTO_L -fprofile-instr-use=$PROF"; EXTRA+=("$LTO_ENV") ;;
  *) echo "unknown variant $V"; exit 2 ;;
esac
RUN="taskpolicy -b nice -n 19"
rm -rf "$BUILD"; mkdir -p "$BUILD"; cd "$BUILD"
# ../src is a symlink to src/ruby-proposed-core: the same relative source path as the
# ruby-variants builds, so PGO's per-file function names match.
$RUN ../src/configure --prefix="$PREFIX" --enable-yjit --enable-zjit --disable-install-doc \
  --with-opt-dir="$OPTDIRS" \
  --with-baseruby=/opt/homebrew/opt/ruby/bin/ruby \
  optflags="$OPT $CF" LDFLAGS="$LF" ${EXTRA[@]+"${EXTRA[@]}"} "$@" > configure.log 2>&1
export LLVM_PROFILE_FILE=$BUILD/buildtime-prof/%4m.profraw
$RUN make -j4 > make.log 2>&1
$RUN make install > install.log 2>&1
echo "built $PREFIX"
