Tested, on master 8b26712bad:

- macOS 26.7.3 arm64, Apple clang 21.0.0, ld-1267, `CFLAGS=-flto=thin LDFLAGS=-flto=thin`, both fixes: configure finds prefix `_` and adds `-Wl,-export_dynamic`. Builds with YJIT and ZJIT. `make btest` 2,162/2,162, `make test` passes, `make test-all` 42,336 tests with 0 failures and 1 error (TestSocket#test_udp_server, environmental, see below). `ruby` exports 1,922 globals; extensions load.
- macOS, no LTO, both fixes: prefix `_`, `-Wl,-export_dynamic` in LDFLAGS. `make btest` 2,162/2,162, `make test` passes, `make test-all` 0 failures and 1 error (the same test). Extensions load.
- macOS, no LTO, unpatched: `make btest` 2,162/2,162, `make test` passes, `make test-all` 0 failures and 1 error (the same test). Extensions load.
- macOS, no LTO, effect of fix 2: `config.h` is identical, and the Makefiles differ only in LDFLAGS. `ruby` linked from the same objects with and without `-Wl,-export_dynamic` is byte-identical, and so is a bundle (json/ext/parser.bundle). Across the two full builds, `ruby` has the same size and the same 1,922 exported names, and all 338 bundles have the same sizes and exported names.
- The test-all error, TestSocket#test_udp_server (EADDRNOTAVAIL from sendmsg), comes from a VM bridge interface on the test machine whose address ends in .0. It fails the same way with and without LTO, patched and unpatched.
- Linux aarch64 (Ubuntu 24.04), GCC 13.3, `CFLAGS=-flto LDFLAGS=-flto`, both fixes: prefix NONE, as before the patch. Builds; `make btest` 2,162/2,162, `make test` passes, extensions load.
- Linux aarch64, clang 18.1 + lld, `CFLAGS=-flto=thin LDFLAGS="-flto=thin -fuse-ld=lld"`, both fixes: prefix NONE, as before. Builds; `make btest` 2,162/2,162, `make test` passes, extensions load.
- Linux, configure only, unpatched vs fix 1 vs both fixes, for the two setups above and for the CI forms (`--with-gcc='gcc -flto=auto -ffat-lto-objects -Werror=lto-type-mismatch'`, `--with-gcc='clang -flto=auto'` with `--enable-shared`): prefix NONE every time. Makefile and `config.h` are identical across the three trees, and fix 2 never applies (no `-bundle_loader`).

Not tested:

- `make test-all` on Linux.
- The CI compilers themselves (clang 23, GCC 15) and x86_64 Linux.
- ZJIT on Linux (Ubuntu's rustc 1.75 builds YJIT only).
- `--enable-shared` on macOS, Intel Macs, GCC on macOS, 32-bit mingw.
- `make install`, and a gem's native extension built against an installed LTO ruby.
- Ruby releases before master (the bug likely dates from 3.3; not built).
