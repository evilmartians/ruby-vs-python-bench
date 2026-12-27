#!/usr/bin/env bash
# Build a variant of Ruby master 8b26712bad (copy in src/ruby-variants/src) into opt/ruby-master-<variant>.
# Usage: build.sh <variant> [extra configure args...]
#   variants: o3 (control), lto, pgo-gen, pgo (needs pgo.profdata), pgo-jemalloc, pgo-m2, bigdiv
# Same configure line as upstream/fresh_master.sh, plus the variant's flags. Runs under nice -n 10.
set -eu
V=$1; shift
B=$(cd "$(dirname "$0")/../.." && pwd)
VD=$B/src/ruby-variants
BUILD=$VD/build-$V
PREFIX=$B/opt/ruby-master-$V
PROF=$VD/pgo.profdata
export PKG_CONFIG_PATH=/opt/homebrew/opt/openssl@3/lib/pkgconfig:/opt/homebrew/opt/libyaml/lib/pkgconfig:/opt/homebrew/opt/libffi/lib/pkgconfig

OPT="-O3 -fno-fast-math"
LTO_C="-flto=thin"
LTO_L="-flto=thin -Wl,-export_dynamic -Wl,-cache_path_lto,$VD/ltocache-$V"
# configure finds the C symbol prefix by running nm on a compiled test object. Under -flto that
# object is LLVM bitcode, which configure's `nm --no-llvm-bc` skips, so it records no prefix and
# the build then misnames coroutine_transfer and drops every Rust JIT symbol. Darwin's prefix is "_".
LTO_ENV="rb_cv_symbol_prefix=_"
CF=""; LF=""; EXTRA=()
OPTDIRS=/opt/homebrew/opt/openssl@3:/opt/homebrew/opt/libyaml:/opt/homebrew/opt/libffi:/opt/homebrew/opt/readline:/opt/homebrew/opt/gmp
case $V in
  o3)            ;;
  lto)           CF="$LTO_C"; LF="$LTO_L"; EXTRA+=("$LTO_ENV") ;;
  pgo-gen)       CF="-fprofile-instr-generate"; LF="-fprofile-instr-generate" ;;
  pgo|pgo-jemalloc|pgo-m2)
                 CF="$LTO_C -fprofile-instr-use=$PROF -Wno-profile-instr-unprofiled -Wno-profile-instr-out-of-date -Wno-backend-plugin"
                 LF="$LTO_L -fprofile-instr-use=$PROF"; EXTRA+=("$LTO_ENV")
                 # jemalloc's dir joins the main --with-opt-dir list below: a second --with-opt-dir
                 # replaces the first, which silently dropped GMP in the first try.
                 [ "$V" = pgo-jemalloc ] && { EXTRA+=(--with-jemalloc); OPTDIRS="$OPTDIRS:/opt/homebrew/opt/jemalloc"; }
                 [ "$V" = pgo-m2 ] && CF="$CF -mcpu=apple-m2" ;;
  bigdiv)        ;;  # plain -O3, source copy srcbd with bignum.c patched (see research/build.md)
  *) echo "unknown variant $V"; exit 2 ;;
esac

rm -rf "$BUILD"; mkdir -p "$BUILD"; cd "$BUILD"
# Same relative source path for every variant, so PGO's per-file names match between gen and use.
SRCDIR=src; [ "$V" = bigdiv ] && SRCDIR=srcbd
nice -n 10 ../$SRCDIR/configure --prefix="$PREFIX" --enable-yjit --enable-zjit --disable-install-doc \
  --with-opt-dir="$OPTDIRS" \
  --with-baseruby=/opt/homebrew/opt/ruby/bin/ruby \
  optflags="$OPT $CF" LDFLAGS="$LF" ${EXTRA[@]+"${EXTRA[@]}"} "$@" > configure.log 2>&1
# Profiles written by build-time miniruby runs are not training data: send them to a scratch dir.
export LLVM_PROFILE_FILE=$BUILD/buildtime-prof/%4m.profraw
nice -n 10 make -j6 > make.log 2>&1
nice -n 10 make install > install.log 2>&1
echo "built $PREFIX"
