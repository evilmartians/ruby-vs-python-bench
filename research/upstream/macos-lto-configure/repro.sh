#!/usr/bin/env bash
# Reproduce: Ruby master fails to link miniruby on macOS when built with -flto=thin.
# Tested on macOS 26.7.3 arm64, Apple clang 21.0.0 (clang-2100.1.1.101), rustc 1.95.0,
# ruby/ruby master 8b26712bad. Run from a ruby/ruby checkout.
set -eu

# 0. The mechanism in four commands: nm --no-llvm-bc cannot read a -flto object.
cat > /tmp/sym.c <<'EOF'
extern void conftest_external(void) {}
EOF
clang -c /tmp/sym.c -o /tmp/plain.o
clang -flto=thin -c /tmp/sym.c -o /tmp/lto.o
nm --no-llvm-bc /tmp/plain.o              # T _conftest_external
nm --no-llvm-bc /tmp/lto.o || true        # error: ... not recognized as a valid object file
nm /tmp/lto.o                             # T _conftest_external (bitcode reader on)

# 1. The build. YJIT and ZJIT are on by default when rustc is installed.
./autogen.sh
mkdir -p build-lto && cd build-lto
../configure CFLAGS=-flto=thin LDFLAGS=-flto=thin --disable-install-doc
grep 'prefix of external symbols' config.log   # result: NONE (should be _)
grep '^SYMBOL_PREFIX' Makefile                 # SYMBOL_PREFIX =
make -j4                                       # fails at "linking miniruby"
# Undefined symbols for architecture arm64:
#   "_coroutine_transfer", referenced from: _fiber_setcontext ...
#   "_rb_yjit_...", "_rb_zjit_..." (89 more)
nm coroutine/arm64/Context.o                   # T coroutine_transfer   (no underscore)
wc -c target/release/libruby.symbols           # 0

# 2. Workaround without the patch:
#   ../configure CFLAGS=-flto=thin LDFLAGS="-flto=thin -Wl,-export_dynamic" rb_cv_symbol_prefix=_
# 3. With fix-symbol-prefix-under-lto.patch applied (then ./autogen.sh), step 1 records "_" and links.
