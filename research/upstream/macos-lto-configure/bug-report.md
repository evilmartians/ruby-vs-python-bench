Tracker: Bug

Subject: configure misdetects the symbol prefix under -flto on macOS, so miniruby fails to link

ruby -v: ruby 4.1.0dev (2026-12-21T19:49:49Z master 8b26712bad) +PRISM [arm64-darwin25]

Backport: (leave to the maintainers; I think 3.3 onward is affected, but I only built master)

---

Description:

I tried to build master on macOS with ThinLTO. It fails at `linking miniruby`.

Environment: macOS 26.7.3 on arm64, Apple clang 21.0.0 (clang-2100.1.1.101), the Command Line Tools `nm` (llvm-nm), rustc 1.95.0.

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

On macOS it should be `_`. Then the link fails:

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

The prefix check runs `$NM` on a compiled test object. Under `-flto` that object is LLVM bitcode. `$NM` is `nm --no-llvm-bc`, which configure sets so nm ignores the bitcode in the Rust archive. With that flag nm can't read the test object:

```
$ clang -flto=thin -c t.c -o t.o
$ nm t.o
---------------- T _conftest_external
$ nm --no-llvm-bc t.o
nm: error: t.o: The file was not recognized as a valid object file
```

The error goes to `/dev/null` (since cbd763a46b), so the check returns `NONE` and `SYMBOL_PREFIX` is empty. Two things then break:

- `coroutine/arm64/Context.S` defines `coroutine_transfer` without the underscore.
- `defs/jit.mk` builds the Rust export list with `sed '/^rb_/p'`. Every name starts with `_rb_`, so the list is empty and the partial link hides all YJIT and ZJIT symbols.

`rb_cv_symbol_prefix=_` works around it.

On Linux the right prefix is empty, so the same failed check gives the right answer by accident. I think that is why the clang LTO CI job passes.

### Patch

The prefix doesn't depend on LTO, so I compile the test object with `-fno-lto`. Then any nm can read it, and `--no-llvm-bc` can stay for the Rust archive.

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

With it configure finds `_` and the build links.

### A second problem after that

The LTO `ruby` then crashes on startup:

```
$ ./ruby -e 'p 1'
.ext/arm64-darwin25/enc/encdb.bundle: [BUG] Segmentation fault at 0x0000000000000000
...
encdb.bundle(Init_encdb+0x2c)
ruby(dln_load_feature)
```

`miniruby` and `make btest` are fine, because they load no extension bundles.

By default the macOS build is static, and extension bundles bind to the `ruby` executable through `-bundle_loader`. ld64 exports every global of an executable, but under LTO it drops the ones nothing in the executable calls, unless you pass `-export_dynamic`. The LTO `ruby` exports 887 globals. A normal build exports 1,927. `rb_encdb_declare` and the other functions `encdb.bundle` needs are missing.

A non-LTO build doesn't need the flag, and configure doesn't add one on darwin. Linux already gets `-rdynamic`. CPython adds `-Wl,-export_dynamic` to its LTO flags on macOS for the same reason.

So I also add the flag when extensions are bundles bound to the executable. Without LTO it changes nothing.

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

With the first change and `-Wl,-export_dynamic` on the `ruby` link, the LTO build passes `make btest` (2162 tests) and `make test`. Extensions load, and `--yjit` and `--zjit` run. With the second change configure adds the flag to `LDFLAGS` by itself.

I can open a pull request with both, or split them if you prefer.

Related: #18019 and #18745 had the same `_coroutine_transfer` error from the same check, caused by an old GNU `nm` there.
