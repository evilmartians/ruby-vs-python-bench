# Ruby master does not build with -flto on macOS

Checked from scratch on 2026-12-22, on ruby/ruby master 8b26712bad (source copy:
`src/ruby-lto-bug`, made with `cp -c -R src/ruby-fresh`, then `git clean -xdf`).

Machine: macOS 26.7.3 (25G342), arm64. Apple clang 21.0.0 (clang-2100.1.1.101).
`nm` is the Command Line Tools llvm-nm (Apple LLVM 21.0.0). rustc 1.95.0, autoconf 2.73.

## Verdict

The claim holds, with one correction.

| Part of the claim | Result |
|---|---|
| configure finds the symbol prefix by running `$NM` on a test object, and `$NM` is `nm --no-llvm-bc` | True. `configure.ac` line 344 appends `--no-llvm-bc` whenever `nm --help` mentions it, which Apple's llvm-nm does. The probe is at line 4133. |
| Under `-flto` the object is bitcode, so configure records no prefix | True. `checking for prefix of external symbols... NONE`, so `SYMBOL_PREFIX` is empty. It should be `_`. |
| `coroutine_transfer` gets the wrong name and no Rust JIT symbols are exported, so the link fails | True. `miniruby` fails to link with 90 undefined symbols: `_coroutine_transfer` and 89 `_rb_yjit_*`/`_rb_zjit_*`. |
| `rb_cv_symbol_prefix=_` works around it | Consistent with what I saw: with the prefix fixed in configure, the build links. I tested the configure fix, not the variable itself. The earlier build in `src/ruby-variants` used the variable. |
| Linking also needs `-Wl,-export_dynamic` | **Corrected.** Linking works without it. The `ruby` it produces crashes on startup instead, in `Init_encdb`, when it loads its first extension bundle. `miniruby` and `make btest` are fine, because they load no bundles. This is a second bug, separate from the prefix one. |
| CPython's configure adds `-Wl,-export_dynamic` on macOS | True, but only as part of its LTO flags (`LTOFLAGS` for Darwin in `src/cpython/configure.ac`, line 2226). |

The earlier notes (research/build.md) also say the strip flags check "misfires" with `-A -n`.
That has nothing to do with LTO: the normal non-LTO build in `src/ruby-fresh` also records `-A -n`.

## Bug 1: the symbol prefix probe cannot read a -flto object

The probe (`configure.ac`, "build section"):

```sh
AC_COMPILE_IFELSE([AC_LANG_PROGRAM([[extern void conftest_external(void) {}]], [[]])],[
    rb_cv_symbol_prefix=`$NM conftest.$ac_objext 2>/dev/null |
                         sed -n ['/.*T[ 	]\([^ 	]*\)conftest_external.*/!d;s//\1/p;q']`
```

It compiles with the user's `CFLAGS`, so under `-flto=thin` `conftest.o` is LLVM bitcode
(`file`: "LLVM bitcode, wrapper"). `$NM` is `nm --no-llvm-bc`, and that turns off llvm-nm's bitcode
reader:

```
$ clang -flto=thin -c c.c -o lto.o
$ nm lto.o
---------------- T _conftest_external
$ nm --no-llvm-bc lto.o
nm: error: lto.o: The file was not recognized as a valid object file
```

The error goes to `/dev/null`, so `sed` sees nothing, the result is `NONE`, and `SYMBOL_PREFIX` becomes
empty. config.log shows only the compile and `result: NONE`, with no error at all:

```
configure:34472: checking for prefix of external symbols
configure:34490: clang -std=gnu23 -c -flto=thin -fdeclspec -D_XOPEN_SOURCE -D_DARWIN_C_SOURCE -D_DARWIN_UNLIMITED_SELECT -D_REENTRANT conftest.c >&5
configure:34490: $? = 0
configure:34505: result: NONE
```

Two things read `SYMBOL_PREFIX` and break on Mach-O:

- `coroutine/arm64/Context.S` is assembled with `-DPREFIXED_SYMBOL(name)=name`, so it defines
  `coroutine_transfer` while C code calls `_coroutine_transfer`. `nm coroutine/arm64/Context.o`:
  `T coroutine_transfer`.
- `defs/jit.mk` builds `target/release/libruby.symbols`, the export list for the partial link of the
  Rust JIT archive, with `sed -n '/^rb_/p'` over nm output whose names all start with `_rb_`.
  The list is 0 bytes, so `ld -r -exported_symbols_list` hides every Rust symbol. With `_` the same
  pipeline gives 97 lines.

The link error:

```
linking miniruby
Undefined symbols for architecture arm64:
  "_coroutine_transfer", referenced from:
      _fiber_setcontext in
      _ruby_coroutine_start in
      _thread_sched_wait_running_turn in
  "_rb_yjit_...", "_rb_zjit_..." (89 more)
ld: symbol(s) not found for architecture arm64
clang: error: linker command failed with exit code 1 (use -v to see invocation)
make: *** [miniruby] Error 1
```

(`build-lto-unpatched/make.log` in the source copy; the full link line is in
`build-lto-unpatched/make-miniruby-v1.log`.)

### History

- `--no-llvm-bc` went into `NM` in 08324ab9eb (2023-04-08, GitHub PR #7677). It was meant for
  Rust archives built by a newer LLVM than nm's. The prefix probe started using it from then on,
  so this has probably been broken for clang `-flto` on macOS since Ruby 3.3. I did not build 3.3
  to confirm.
- GitHub PR #17374 (merged 2026-06-17) saw the same "not recognized" errors in the Linux clang LTO
  CI log and added `2>/dev/null` to this probe. That hid the error and left the wrong result in
  place. PR #17375, which tried dropping `--no-llvm-bc`, was closed: the flag still keeps nm quiet
  on rustc's newer bitcode in the Rust archive.

### The fix (0001)

The prefix is part of the platform ABI and does not depend on LTO. So the probe now compiles its
object with `-fno-lto` added (GCC and clang only; both take it, and the last `-flto`/`-fno-lto` wins).
`conftest.o` is then a native object that any nm reads, including `nm --no-llvm-bc`, `gcc-nm`
without a plugin, or an nm older than the compiler. `--no-llvm-bc` stays where it is for the Rust
archive.

Options I did not take:

- Strip `--no-llvm-bc` for the probe only. Works with Apple clang and Apple nm, which share an LLVM.
  Fails again when the compiler's LLVM is newer than nm's, which is the exact case the flag exists for.
- Read GCC/clang's predefined `__USER_LABEL_PREFIX__` instead of running nm. No nm at all, and it
  would also cover Bug #18019 (GNU `gnm` from Homebrew binutils cannot read Mach-O). It needs a
  fallback for other compilers and is a bigger change.
- Default to `_` on darwin. Hides the probe instead of fixing it.

## Bug 2: a static LTO ruby does not export what its extension bundles need

Separate from bug 1. It shows up as soon as bug 1 is fixed. By default on macOS Ruby builds a static
`ruby` (`ENABLE_SHARED = no`), and extensions are bundles linked with
`-bundle_loader ruby -Wl,-undefined,dynamic_lookup`. They bind to globals in the executable.

ld64 exports every global of an executable by default. Under LTO it may drop or internalize globals
that nothing in the link calls, unless `-export_dynamic` is given. ld(1): "Preserves all global
symbols in main executables during LTO. Without this option, Link Time Optimization is allowed to
inline and remove global functions." A four-line test (`m.c`: `used()`, `unused_api()`, `main`):

```
nolto        noexport               __mh_execute_header _main _unused_api _used
nolto        -Wl,-export_dynamic    __mh_execute_header _main _unused_api _used
-flto=thin   noexport               __mh_execute_header _main
-flto=thin   -Wl,-export_dynamic    __mh_execute_header _main _unused_api _used
```

On the Ruby build with only fix 0001: the build succeeds and `make btest` (miniruby) passes, but
`./ruby -e 'p 1'` crashes:

```
.ext/arm64-darwin25/enc/encdb.bundle: [BUG] Segmentation fault at 0x0000000000000000
...
encdb.bundle(Init_encdb+0x2c)
ruby(dln_load_feature)
```

`encdb.bundle` needs `_rb_encdb_declare`, `_rb_encdb_alias`, `_rb_encdb_dummy`, `_rb_encdb_replicate`
and `_rb_enc_set_base`; the LTO `ruby` exports none of them. `nm -gU ruby` counts 887 globals,
against 1,927 in the normal non-LTO build and 1,922 in the LTO build relinked with
`-Wl,-export_dynamic`. After that relink, 12 extensions load (json, psych, openssl, ripper, socket,
zlib, date, ...), `--yjit` and `--zjit` run, `make btest` passes 2,162 of 2,162 and `make test`
passes.

Does a non-LTO build already pass an equivalent flag? No. configure adds nothing on darwin, and
nothing is needed: without LTO ld64 exports every global anyway. Linux already gets `-rdynamic` or
`-Wl,-export-dynamic` from configure, and that also tells the LTO plugin to keep exported symbols.
With `--enable-shared` the API lives in `libruby.dylib`, whose globals stay exported under LTO.

### The fix (0002)

In the darwin block that already probes `-undefined dynamic_lookup`, when extensions are bundles
bound to the executable (`EXTDLDFLAGS` has `-bundle_loader`), add `-Wl,-export_dynamic` to `LDFLAGS`
if the linker accepts it. (My first version set `LDFLAGS` inside `RUBY_TRY_LDFLAGS`'s success
branch. That macro restores `LDFLAGS` after the test, so the flag was lost. The patch now records
the result in `flag`, as the `dynamic_lookup` loop does, and appends afterwards.) Without LTO the flag changes nothing (table above). It goes in `LDFLAGS`,
like the Linux `-rdynamic`, and so also reaches bundle links, where ld64 accepts it silently.

## Linux, by reading the code

- **GCC `-flto`:** `RUBY_CHECK_PROG_FOR_CC` sets `NM=gcc-nm`, which loads the LTO plugin and lists
  symbols of slim GIMPLE objects. `gcc-nm --help` does not mention `llvm-bc`, so no flag. The probe
  works. CI's "GCC 15 LTO" job also uses `-ffat-lto-objects`.
- **clang `-flto`/`-flto=thin`:** `NM=llvm-nm` with `--no-llvm-bc`, so the probe fails the same way
  and records `NONE`. On ELF the right prefix is empty, so `NONE` becomes the right answer by
  accident. That is why CI's "clang 23 LTO" job passes. The same holds for x86_64 mingw, but 32-bit
  mingw uses `_` and would break like macOS.
- **Exports:** Linux already links with `-rdynamic`/`-Wl,-export-dynamic`, so bug 2 does not apply.

## Build results

| Build dir (in `src/ruby-lto-bug`) | configure | Result |
|---|---|---|
| `build-lto-unpatched` | `CFLAGS=-flto=thin LDFLAGS=-flto=thin` | prefix `NONE`; `miniruby` fails to link, 90 undefined symbols |
| `build-lto-patched` | same, with 0001 | prefix `_`; builds; `make btest` 2,162/2,162 on miniruby; `./ruby` crashes in `Init_encdb` |
| same, `ruby` relinked with `-Wl,-export_dynamic` | | `make btest` and `make test` pass; extensions load; YJIT and ZJIT run |
| `build-lto-combined` | same, with 0001 + 0002, fresh configure | configure only: prefix `_`, `checking whether -Wl,-export_dynamic is accepted as LDFLAGS... yes`, and the Makefile has `LDFLAGS = $(CFLAGS) -L. -flto=thin -fstack-protector-strong -Wl,-export_dynamic`. I stopped its `make` during the extension configure step, because it held the machine at load 40 during a timed benchmark. |

What is and is not tested end to end: 0001 by a full build (`build-lto-patched`). 0002 by its
configure output in `build-lto-combined`, plus a full test of its effect: `ruby` in
`build-lto-patched` relinked with the same link line plus `-Wl,-export_dynamic`
(`make ruby XLDFLAGS='-fstack-protector-strong -Wl,-pie -framework CoreFoundation -Wl,-export_dynamic'`,
log in `relink.log`). A full build of 0001 + 0002 from scratch has not finished. When the machine is
free, finish it with `make -j4 && make btest && make test` in `build-lto-combined`.

`make btest` under `taskpolicy -b` failed once on `test_yjit_30k_methods.rb` with a 180-second
timeout. The same test passes in 1.3 seconds at normal priority. Background QoS throttles the run;
LTO is not the cause.

All configure and make runs used `taskpolicy -b nice -n 19` and `make -j4`. The btest/test reruns
after the benchmark ended used `nice -n 19` only.

## Existing reports

Searched GitHub ruby/ruby PRs, the web, and bugs.ruby-lang.org through its JSON API (the HTML
pages block bots, `search.json` and `issues.json` do not): subjects containing "lto" (14 issues),
full-text `rb_cv_symbol_prefix` (2 hits, both below), `export_dynamic` (0), `no-llvm-bc` (4
commits, no issues), "lto macOS" (nothing relevant). I found no report of this bug.

Related:

- [GitHub PR #17374](https://github.com/ruby/ruby/pull/17374) (merged 2026-06-17): silenced nm's
  "not recognized" errors on LTO bitcode, including in this probe. It hid this bug.
- [GitHub PR #17375](https://github.com/ruby/ruby/pull/17375) (closed): tried removing `--no-llvm-bc`.
- [GitHub PR #7677](https://github.com/ruby/ruby/pull/7677): put `--no-llvm-bc` into `NM`.
- [Bug #18019](https://bugs.ruby-lang.org/issues/18019) (2021) and
  [Bug #18745](https://bugs.ruby-lang.org/issues/18745) (2022): the same `_coroutine_transfer` link
  error on macOS, from the same probe, but because GNU `gnm` could not read Mach-O. Closed after
  upgrading binutils. The suggested workaround there was also `rb_cv_symbol_prefix=_`.
- [Bug #21620](https://bugs.ruby-lang.org/issues/21620): GCC `-flto` miniruby misbehavior on Linux. A
  different problem.

## Files

- `repro.sh`: the exact commands.
- `0001-configure-symbol-prefix-under-lto.patch`: bug 1.
- `0002-configure-darwin-export-dynamic.patch`: bug 2 (applies on top of 0001).
- `combined.patch`: both, as one `git diff` of `configure.ac`. Applies cleanly to master 8b26712bad
  and to master 8c579c076 (2026-12-22).
- `bug-report.md`: draft for bugs.ruby-lang.org. Not posted.
