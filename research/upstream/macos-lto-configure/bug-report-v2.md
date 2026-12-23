Tracker: Bug

Subject: configure finds no symbol prefix under -flto on macOS, so miniruby fails to link

ruby -v: ruby 4.1.0dev (2026-12-21T19:49:49Z master 8b26712bad) +PRISM [arm64-darwin25]

Backport: probably 3.3 and later. #7677 is in v3_3_0 and not in v3_2_0. I only built master.

---

I was building master with ThinLTO on macOS, to compare it with CPython built with `--enable-optimizations --with-lto`. The build fails at `linking miniruby`.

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

Since 08324ab9eb (#7677), `NM` is `nm --no-llvm-bc`. The flag keeps nm quiet on the Rust archive, whose bitcode comes from a newer LLVM than nm's. The prefix check runs `$NM` on a test object built with the user's CFLAGS. Under `-flto` that object is LLVM bitcode, and `nm --no-llvm-bc` cannot read it:

```
$ clang -flto=thin -c t.c -o t.o
$ nm t.o
---------------- T _conftest_external
$ nm --no-llvm-bc t.o
nm: error: t.o: The file was not recognized as a valid object file
```

Since cbd763a46b (#17374) this error goes to `/dev/null`, so the check records `NONE` without a message. With an empty `SYMBOL_PREFIX`:

- `coroutine/arm64/Context.S` defines `coroutine_transfer` without the underscore.
- `defs/jit.mk` builds the Rust export list with `sed -n '/^$(SYMBOL_PREFIX)rb_/p'`. With the empty prefix the pattern is `^rb_`, but on macOS every name starts with `_rb_`. So `libruby.symbols` is empty, and the partial link hides every YJIT and ZJIT symbol.

`rb_cv_symbol_prefix=_` works around it.

On Linux the correct prefix is empty, and configure turns `NONE` into an empty prefix. So the same failed check gives the right result there. I think this is why the clang LTO CI job passes.

### Fix 1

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

### Second problem: `ruby` crashes when it loads an extension

```
$ ./ruby -e 'p 1'
.ext/arm64-darwin25/enc/encdb.bundle: [BUG] Segmentation fault at 0x0000000000000000
...
encdb.bundle(Init_encdb+0x2c)
ruby(dln_load_feature)
```

`miniruby` and `make btest` load no extension bundles, so they still pass.

On macOS the extension bundles link against the `ruby` executable with `-bundle_loader`. Under LTO, ld64 removes the globals that nothing inside the executable calls, unless it gets `-export_dynamic`. `nm -gU ruby` counts 887 globals in the LTO build and 1,927 in a build without LTO. `rb_encdb_declare` is one of the missing ones. Without LTO the flag changes nothing. Linux already passes `-rdynamic`, and CPython adds `-Wl,-export_dynamic` to its LTO flags on macOS.

### Fix 2

Add the flag when extensions are bundles linked against the executable:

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

### Testing

- Fix 1 and `-Wl,-export_dynamic` on the `ruby` link: `make btest` (2162 tests) and `make test` pass. Extensions load (json, psych, openssl and 9 others), and `--yjit` and `--zjit` run.
- Fix 2: configure prints `checking whether -Wl,-export_dynamic is accepted as LDFLAGS... yes`, and the flag is in the Makefile's `LDFLAGS`. A clean build with both fixes: [RESULT].

I can open one pull request with both fixes, or one for each. Which do you prefer?

Related: #18019 and #18745 failed with the same `_coroutine_transfer` error in this check. Their cause was an old GNU `nm`, and their workaround was also `rb_cv_symbol_prefix=_`.
