<!-- Filed as https://bugs.ruby-lang.org/issues/22830 on December 26, 2026, with the three patches attached. -->

Tracker: Bug

Subject: configure finds no symbol prefix under -flto on macOS, so miniruby fails to link

ruby -v: ruby 4.2.0dev (2026-12-26T10:14:36Z master 2557f930f0) +PRISM [arm64-darwin25]

Backport: probably 3.3 and later, including 4.1. [GH-7677](https://github.com/ruby/ruby/pull/7677) is in v3_3_0 and not in v3_2_0. I only built master.

---

On macOS, Ruby built with `-flto` does not link. configure cannot read its LTO test object, so it finds no symbol prefix (`NONE` instead of `_`), and `miniruby` fails with 90 undefined symbols. The first attached patch builds that test object with `-fno-lto`. The second adds `-Wl,-export_dynamic`: without it, the linked `ruby` crashes when it loads an extension. On Linux, with GCC and clang LTO, `config.h` and the Makefile are identical with and without both patches.

### How to reproduce

A quick check, without building Ruby:

```
$ echo 'void conftest_external(void) {}' > t.c
$ clang -flto=thin -c t.c -o t.o
$ nm t.o
---------------- T _conftest_external
$ nm --no-llvm-bc t.o
nm: error: t.o: The file was not recognized as a valid object file
```

configure runs `nm --no-llvm-bc` on an object like this one. The full build:

macOS 26.7.3 on arm64, Apple clang 21.0.0 (clang-2100.1.1.101), the Command Line Tools `nm` (llvm-nm), rustc 1.95.0:

```
./autogen.sh
mkdir build && cd build
../configure CFLAGS=-flto=thin LDFLAGS=-flto=thin --disable-install-doc
make -j4
```

configure prints:

```
checking for prefix of external symbols... NONE
```

On macOS it should be `_`. Then:

```
linking miniruby
Undefined symbols for architecture arm64:
  "_coroutine_transfer", referenced from:
      _fiber_setcontext in
      _ruby_coroutine_start in
      _thread_sched_wait_running_turn in
  "_rb_yjit_...", "_rb_zjit_..." (89 more)
ld: symbol(s) not found for architecture arm64
```

### Cause

Since 08324ab9eb ([GH-7677](https://github.com/ruby/ruby/pull/7677)), `NM` is `nm --no-llvm-bc`. The flag keeps nm quiet on the Rust archive, whose bitcode comes from a newer LLVM than nm's. The prefix check runs `$NM` on a test object built with the user's CFLAGS. Under `-flto` that object is LLVM bitcode, and `nm --no-llvm-bc` cannot read it, as the quick check above shows.

Since cbd763a46b ([GH-17374](https://github.com/ruby/ruby/pull/17374)) this error goes to `/dev/null`, so the check records `NONE` without a message. With an empty `SYMBOL_PREFIX`:

- `coroutine/arm64/Context.S` defines `coroutine_transfer` without the underscore.
- `defs/jit.mk` builds the Rust export list with `sed -n '/^$(SYMBOL_PREFIX)rb_/p'`. With the empty prefix the pattern is `^rb_`, but on macOS every name starts with `_rb_`. So `libruby.symbols` is empty, and the partial link hides every YJIT and ZJIT symbol.

`rb_cv_symbol_prefix=_` works around it.

On Linux the correct prefix is empty, and configure turns `NONE` into an empty prefix. So the same failed check gives the right result there. With clang 18 on Linux, `llvm-nm --no-llvm-bc` fails on the test object in the same way. I think this is why the clang LTO CI job passes.

### Fix for the prefix check

The prefix is fixed by the platform ABI. It does not change with LTO. So I build the test object with `-fno-lto`. Then any nm can read it, and `--no-llvm-bc` can stay for the Rust archive. GCC and clang both accept `-fno-lto`; I tested only Apple clang.

```diff
 AC_CACHE_CHECK([for prefix of external symbols], rb_cv_symbol_prefix, [
+    # The prefix belongs to the platform ABI, not to LTO.  Under -flto the
+    # object would be LLVM bitcode or GCC IR, which $NM may not read (it
+    # carries --no-llvm-bc), so build a native object here.
+    save_CFLAGS="$CFLAGS"
+    AS_IF([test "$GCC" = yes], [CFLAGS="$CFLAGS -fno-lto"])
     AC_COMPILE_IFELSE([AC_LANG_PROGRAM([[extern void conftest_external(void) {}]], [[]])],[
 	rb_cv_symbol_prefix=`$NM conftest.$ac_objext 2>/dev/null |
 			     sed -n ['/.*T[ 	]\([^ 	]*\)conftest_external.*/!d;s//\1/p;q']`
 	],
 	[rb_cv_symbol_prefix=''])
+    CFLAGS="$save_CFLAGS"
     test -n "$rb_cv_symbol_prefix" || rb_cv_symbol_prefix=NONE
 ])
```

With this change configure finds `_`, the build links, and `make btest` passes (2162 tests).

### A second problem: `ruby` crashes when it loads an extension

```
$ ./ruby -e 'p 1'
.ext/arm64-darwin25/enc/encdb.bundle: [BUG] Segmentation fault at 0x0000000000000000
...
encdb.bundle(Init_encdb+0x2c)
ruby(dln_load_feature)
```

`miniruby` and `make btest` load no extension bundles, so they still pass.

On macOS the extension bundles link against the `ruby` executable with `-bundle_loader`. Under LTO, ld64 removes the globals that nothing inside the executable calls, unless it gets `-export_dynamic`. `nm -gU ruby` counts 887 globals in the LTO build and 1,927 in a build without LTO. `rb_encdb_declare` is one of the missing ones. Without LTO the flag changes nothing. Linux already passes `-rdynamic`, and CPython adds `-Wl,-export_dynamic` to its LTO flags on macOS.

### Fix for the crash

I am less sure this is the right place for it. Add the flag when extensions are bundles linked against the executable:

```diff
             rm -fr conftest.*
 	done
+        AS_CASE(["$EXTDLDFLAGS"], [*-bundle_loader*], [
+            # Extension bundles bind to symbols in the ruby executable.  Under
+            # LTO, ld64 may drop or hide the globals the executable itself never
+            # calls, unless told to keep them all.
+            flag=-Wl,-export_dynamic
+            RUBY_TRY_LDFLAGS([$flag], [], [flag=])
+            AS_IF([test -n "$flag"], [LDFLAGS="$LDFLAGS $flag"])
+        ])
     ])
 ])
```

### Tested

On today's master 2557f930f0, macOS arm64, `-flto=thin`: without the patches configure prints `NONE` and `miniruby` fails to link with `_coroutine_transfer` and 89 YJIT/ZJIT symbols undefined. With both patches it finds `_`, adds `-Wl,-export_dynamic`, builds, loads extensions, and `make btest` passes 2165/2165.

The rest was tested on master 8b26712bad (December 21):

- macOS arm64, Apple clang 21, `-flto=thin`, both changes: configure finds `_` and adds `-Wl,-export_dynamic`. Builds with YJIT and ZJIT. `make btest` 2162/2162, `make test` passes, `make test-all` 42,336 tests, 0 failures, 1 error. Extensions load.
- macOS without LTO, with and without both changes: the same results. `config.h` is identical; the Makefiles differ only in `LDFLAGS`. `ruby` linked from the same objects with and without `-Wl,-export_dynamic` is byte-identical, and so is a bundle.
- The one `test-all` error is `TestSocket#test_udp_server` (`EADDRNOTAVAIL`). It fails the same way on every build here, patched or not, with or without LTO. It comes from a VM network interface on my machine.
- Linux aarch64 (Ubuntu 24.04), GCC 13.3 `-flto` and clang 18.1 ThinLTO with lld, both changes: the prefix is still empty, as before. Builds, `make btest` 2162/2162, `make test` passes, extensions load. For these setups and for the CI forms of the LTO jobs, the Makefile and `config.h` are identical with and without the patch.

### Not tested

- `make test-all` on Linux; x86_64; the CI compilers (clang 23, GCC 15); ZJIT on Linux.
- `--enable-shared` on macOS (extensions link against libruby there, so the second change should not apply), Intel Macs, GCC on macOS, mingw.
- `make install`, and a gem's native extension built against an installed LTO ruby.
- Releases before master.

The patches are attached: `0001` for the prefix check, `0002` for `-export_dynamic`, and `combined.patch` with both.

Related: #18019 and #18745 failed with the same `_coroutine_transfer` error in this check. Their cause was an old GNU `nm`, and their workaround was also `rb_cv_symbol_prefix=_`.
