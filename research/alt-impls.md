# Alternative Ruby implementations and compilers (December 22, 2026)

Lane: Spinel, ZRuby, monoruby, TruffleRuby, JRuby, Natalie, mruby, Artichoke and other AOT
compilers, plus the fair Python counterparts (PyPy, GraalPy, Codon, Shed Skin). Everything here is
a correctness check. No timing claims: other agents shared the machine, and every run below was a
single cold iteration at most. Runtimes printed by those runs are not results.

## Summary

| Implementation | Version installed | web (8) | AWFY (14) | Benchmarks Game (10, small sizes) | Fair Python counterpart |
|---|---|---|---|---|---|
| Spinel (AOT, Ruby subset to C) | master f815e4743 (tag 2026.12.22+445) | 8/8, with two source edits | 14/14, with three source edits | 3/10 (n-body, regex-redux, pidigits with `--int-overflow=promote`) | Codon 0.20.9, Shed Skin 1.0 |
| monoruby (Rust JIT) | master abc3606, "like ruby 4.0.9" | **8/8 unmodified** | **14/14 unmodified** | 6/10 (fork-based programs fail) | PyPy |
| TruffleRuby native | 40.1.1, "like ruby 4.0.10", Oracle GraalVM | 8/8 with `-rerb` | 14/14 unmodified | 3/10 (no `fork`) | GraalPy native 25.6.5.1 |
| TruffleRuby JVM | 40.1.1, Oracle GraalVM JVM | 8/8 with `-rerb` | not run (native checked) | not run | GraalPy JVM (no macOS standalone in this release) |
| JRuby | 10.1.3.1 (Ruby 4.0.9) on OpenJDK 27 | 8/8 with `-rerb` | 14/14 unmodified | 6/10 (no `fork`) | GraalPy JVM / Jython (no Python 3 Jython) |
| ZRuby (Zig) | ReleaseFast+MMTk from 7199aa9; release build 15634e2 | 7/8 with `-rerb` (RequestParse fails) | 14/14 with `Random` renamed | not run | none needed; it is slower than CRuby by its own README |
| PyPy | 3.12 v8.1.1 | 8/8 | 14/14 | 10/10 | (counterpart) |
| GraalPy native | 3.13 25.6.5.1, Oracle GraalVM | 8/8 | 14/14 | 2/10 (multiprocessing breaks) | (counterpart) |
| Codon | 0.20.9 | cannot compile: no `base64`, `hashlib`, `hmac`, `html`, `urllib` | not tried | not tried | (counterpart) |

The two findings worth the measurement agent's time:

1. **monoruby runs every web workload and every AWFY benchmark unmodified on this Mac.** Its
   README says it is "comparable to ruby 4.0.9+YJIT/ZJIT on many benchmarks"
   ([README](https://github.com/sisshiki1969/monoruby)). It is a separate implementation, so it is
   reported as its own config, and its fair counterpart is PyPy (also a from-scratch JIT VM).
2. **Spinel compiles all eight web workloads into one native binary, and all eight checksums
   match CRuby and CPython.** It needed two edits in a copy of `workloads.rb` (below). It is a
   whole-program AOT compiler for a Ruby subset, so its fair counterparts are Python subset
   compilers: Codon and Shed Skin. Codon cannot compile the Python web suite (five standard
   modules missing), so for the web suite Spinel has no Python opponent of its own kind.

## Spinel

**What it is.** Matz's ahead-of-time compiler: Prism parses the Ruby, whole-program type
inference runs over it, C comes out and the system `cc` builds a standalone binary with no Ruby
runtime ([github.com/matz/spinel](https://github.com/matz/spinel), MIT). Matz presented it at
RubyKaigi 2026 in Hakodate and built it with Claude Code
([The Register, May 6, 2026](https://www.theregister.com/devops/2026/05/06/ruby-inventor-matz-working-on-native-compiler-with-ai-help/5230532)).
The early coverage says no threads, `send` or `method_missing`; the December README has since
added threads without a GVL, fibers, Marshal, sockets, an `openssl` package that binds libssl
(Digest, HMAC), its own JSON, its own NFA regexp engine, and a bundled pure-Ruby `erb`, `time`,
`date` and `uri`. Dated releases since `2026.09.12`; today's tag is `2026.12.22`. The README
reports a geometric mean of about 9.6x over Ruby 4.0.9 with YJIT on its 28 benchmarks (measured
December 2, 2026 on an AMD laptop). Sam Ruby has run Roda on it
([Roda on Spinel](https://intertwingly.net/blog/2026/07/20/Roda-on-Spinel.html),
[Spinel on Rails](https://intertwingly.net/blog/2026/06/19/Spinel-on-Rails.html)).
`eval` of a string, ERB templates with code in tags, and `instance_eval(String)` stay refused.

**Build.** `make deps && make` in `opt/src-alt/spinel` (about a minute; needs only cc). The
compiler is `opt/src-alt/spinel/bin/spinel`.

**Web suite: 8/8 checksums match**, from `opt/spinel-work-ormfix/` (a copy of `web/ruby`):

- `require "erb/util"` became `require "erb"`. Spinel bundles `erb` but not `erb/util`. CRuby,
  TruffleRuby and JRuby give the same `ERB::Util` either way.
- OrmHydrate: `Time.new(row[6], in: "UTC")` became `Time.new(row[6].to_s, in: "UTC")`. This is a
  Spinel bug, reduced to nine lines: when the string argument comes out of an Array element
  passed into `initialize`, Spinel dispatches `Time.new` to its year-as-Integer path and raises
  `invalid value for Integer(): "2026-01-02 03:04:05"`. With a local string it works. The `.to_s`
  is a no-op in CRuby. Worth reporting upstream (not filed: this phase posts nothing publicly).

The harness's `Workloads.const_get(name)` compiled fine, so one binary serves all eight:
`harness_spinel NAME ITERATIONS INNER`, the same arguments as `harness.rb`. A three-iteration
run at the `bench/run.py` inner sizes reproduced every checksum; TextProcessing peaked at 11 MB
RSS. An `-O 3` build (`harness_spinel_O3`) also matches on all eight. Spinel's default is `-O2`;
`-O 3` is fair because Python is built PGO+LTO and Spinel's output is already one C unit.

Fairness notes for the web suite: Spinel uses its own regexp engine (not Onigmo), its own JSON,
and libssl HMAC through its package. That is the implementation, as CPython's `re` and `_json`
are CPython's. Integers are 64-bit and raise on overflow by default; every workload masks its
accumulator to 32 bits, so nothing overflows and the checksums agree.

**AWFY: 14/14 verify** (each benchmark raises on a wrong result), from `opt/spinel-awfy/<Bench>/`,
one binary per benchmark because Spinel resolves `require_relative` at compile time and
`run.rb` computes the file name. Edits, all semantics-preserving and in the copies only:

- `run.rb`: the computed `require_relative(benchmark_file)` became a literal per benchmark.
- Bounce, Storage: AWFY's `som.rb` reopens the core `Random` class with its own `initialize`.
  Spinel refuses ("a builtin class's `new` does not run the initialize the program defines").
  Renamed to `SomRandom`, the same fix this project already applied to `Set` (`SomSet`).
- DeltaBlue: added `inputs_do` / `inputs_has_one` stubs (`raise NotImplementedError`) to
  `AbstractConstraint`, which Spinel requires for block-taking methods defined only in subclasses.
- Havlak: renamed the top-level `def max(a, b)` helper to `som_max`. Spinel bug: inside `Vector`
  an implicit-self `max(a, b)` resolves to the builtin `max(n = nil)` and raises
  `wrong number of arguments (given 2, expected 0..1)`.

**Benchmarks Game: 3/10.** n-body and regex-redux match as written; pidigits matches when built
with `--int-overflow=promote` (Spinel's documented switch for CRuby Bignum semantics; the default
raises `integer overflow in *`). The others: fannkuch-redux and binary-trees deadlock (they mix
`Thread`, `IO.pipe` and `Process.fork`; stopped by hand), k-nucleotide's forked closures raise
`undefined method 'call' for nil`, and four refuse to compile (spectral-norm `Marshal.dump` of a
Class, mandelbrot `Hash#join`, fasta `instance_eval` of a String, reverse-complement
`STDIN.each_line(sep)`). The site's fastest Ruby programs are tuned for CRuby's fork; a Spinel
entry would need single-process or threaded programs, which is a different program and has to be
reported as such.

**Adapters for `bench/run.py`.** `run.py` appends `[script, bench, iterations, inner]`. Two shell
adapters drop the script path and exec the binary: `opt/spinel-web.sh` (and
`opt/spinel-web-O3.sh`) for the web suite, `opt/spinel-awfy.sh` for AWFY.

## monoruby

**What it is.** A Ruby VM and JIT written from scratch in Rust by Sakae Isshiki, Prism parser,
register bytecode, generational GC, JIT backends for x86-64 and aarch64; presented at RubyKaigi
2024, 2025 and 2026 ([repo](https://github.com/sisshiki1969/monoruby),
[benchmark dashboards](https://sisshiki1969.github.io/monoruby/bench-arm64/)). Its README says
Rails runs unmodified. Version 0.3.0 reports "like ruby 4.0.9".

**Build.** Needs a pinned nightly Rust (`nightly-2026-09-27`), so rustup was installed locally:
`RUSTUP_HOME=opt/rust/rustup CARGO_HOME=opt/rust/cargo`, then `cargo build --release` in
`opt/src-alt/monoruby` (2 min 12 s). Binary: `opt/src-alt/monoruby/target/release/monoruby`.
Prebuilt binaries exist only for x86-64 Linux.

**Side effect outside the project:** monoruby's `build.rs` writes its stdlib snapshot and a probe
cache to `~/.monoruby/` (31 MB), and its load path also includes the mise-installed Ruby 4.0.10's
`site_ruby` and `vendor_ruby` directories, found by probing host Rubies. The user can delete
`~/.monoruby` after the run; the binary recreates it. `MONORUBY_LOAD_PATH` overrides the probe.
OpenSSL comes from monoruby's own `ext/openssl.bundle` plus Ruby stubs (`stub/openssl/hmac.rb`),
and its regexp engine is its own (`naraku`).

**Results.** Web 8/8 with the original `workloads.rb` (it is the only alternative implementation
here that accepts `require "erb/util"` as written). AWFY 14/14 unmodified. Benchmarks Game 6/10:
n-body, fasta, k-nucleotide, reverse-complement, pidigits and regex-redux match;
fannkuch-redux and spectral-norm (wrong or empty output), mandelbrot and binary-trees fail in the
fork paths.

## TruffleRuby 40.1.1

Latest release December 4, 2026, "like ruby 4.0.10", native and JVM standalones, Oracle GraalVM
and Community builds ([release](https://github.com/truffleruby/truffleruby/releases/tag/graal-40.1.1)).
Installed the Oracle GraalVM builds, native and JVM, as `opt/truffleruby-40.1.1-macos-aarch64`
and `opt/truffleruby-jvm-40.1.1-macos-aarch64`. Oracle GraalVM is under the GraalVM Free Terms;
GraalPy was installed from the same edition so the pair is like for like.

- Web 8/8 with **`-rerb`** on the command line. Without it, `require "erb/util"` raises
  `uninitialized constant ERB`: TruffleRuby's `lib/mri/erb/util.rb` defines `module ERB::Escape`
  without first defining `ERB`, which in CRuby comes from the `erb/escape` C extension. Same
  failure in JRuby and ZRuby. `-rerb` is a runtime flag and changes no source.
- AWFY 14/14 unmodified (native).
- Benchmarks Game 3/10 (n-body, fasta, pidigits): `fork is not available`. Threaded programs
  would run, and TruffleRuby threads run in parallel, but they would be different programs.
- Warm-up: TruffleRuby and GraalPy need far more than 12 iterations to reach peak. `run.py`'s
  "median of the second half of 12" will understate both, and equally, so the pair stays fair,
  but report it.

## JRuby 10.1.3.1

Released December 3, 2026, Ruby 4.0.9 compatible
([release](https://github.com/jruby/jruby/releases/tag/10.1.3.1)). Installed with
`brew install jruby` (pulled `openjdk` 27.0.1.1; `/opt/homebrew/bin/jruby`). Web 8/8 with
`-rerb`, AWFY 14/14 unmodified, Benchmarks Game 6/10 (fannkuch-redux, n-body, fasta,
reverse-complement, pidigits and regex-redux match; spectral-norm, mandelbrot, k-nucleotide and
binary-trees raise `fork is not available on this platform`). Fair counterpart: GraalPy on the JVM, or nothing:
Jython has no Python 3.

## ZRuby

**What it is.** Aaron Patterson's Ruby in Zig, published mid-December 2026: Prism parser, SSA
HIR, register bytecode interpreter, MMTk or a Zig semi-space GC, Ractors, enforced RBS
annotations and sealed builtins ([github.com/tenderlove/zruby](https://github.com/tenderlove/zruby),
Apache 2.0). Targets Ruby master (4.1). Its README is explicit: "ZRuby is slower than CRuby
today"; AOT and a speculative JIT are on the roadmap. No JIT yet.

**Install.** The nightly release binaries (`zruby-mmtk-aarch64-macos`, ReleaseSafe) are in
`opt/zruby-release/`, checksums verified. A ReleaseFast MMTk build from source is in
`opt/zruby-fast/bin/zruby`, built with the pinned Zig `0.18.0-dev.1813+f034c7617`
(`opt/zig/`) and the local rustup `cargo`. Two build snags: Homebrew's `cargo` crashes because
Homebrew's `libgit2` links a missing `libllhttp.9.4.dylib`, and the local cargo's `libgit2-sys`
picked the same broken library through pkg-config until built with `PKG_CONFIG=/usr/bin/false`
(vendored libgit2). Homebrew's libgit2 is left as it was; `brew reinstall libgit2` would fix it.

**Results.** Web 7/8 with `-rerb`. RequestParse fails inside the bundled `uri`:
`String#gsub!: can't modify frozen String: ""` in `URI.decode_www_form` (a ZRuby bug: a string
it yields from `each_line` comes out frozen). AWFY 14/14 once `Random` is renamed `SomRandom`
(`opt/awfy-somrandom/`): ZRuby's sealed builtins refuse `can't redefine frozen method
Random#initialize`. Benchmarks Game not run.

## The fair Python counterparts

- **PyPy 3.12 v8.1.1** (latest; [pypy.org](https://pypy.org/download.html)), checksum verified,
  `opt/pypy3.12-v8.1.1-macos_arm64/bin/pypy3`. Web 8/8, AWFY 14/14, Benchmarks Game 10/10 (fork
  works). Counterpart to monoruby, and the natural opponent for any JIT-only Ruby config.
- **GraalPy 3.13 25.6.5.1**, Oracle GraalVM native
  ([release](https://github.com/oracle/graalpython/releases/tag/graal-25.6.5)),
  `opt/graalpy3.13-25.6.5.1-macos-aarch64/bin/graalpy`. Web 8/8, AWFY 14/14, Benchmarks Game 2/10
  (n-body, pidigits; the `multiprocessing` programs print nothing to stdout and leak semaphores).
  Counterpart to TruffleRuby native. This release ships no macOS JVM standalone for GraalPy.
- **Codon 0.20.9** (December 13, 2026; [exaloop/codon](https://github.com/exaloop/codon)),
  `opt/codon/codon-deploy-darwin-arm64/bin/codon`. A Python-subset AOT compiler with static type
  inference, the closest analog of Spinel. It stops at `import base64`; its stdlib also lacks
  `hashlib`, `hmac`, `html` and `urllib`. `from python import ...` would call CPython, which is
  no longer compiled code. So Codon cannot run the web suite without hand-written replacements.
- **Shed Skin 1.0** (November 20, 2026; [shedskin/shedskin](https://github.com/shedskin/shedskin)),
  restricted Python to C++ with whole-program inference, structurally the same design as Spinel.
  Not installed. Worth trying on AWFY and the Benchmarks Game if Spinel's numbers are published,
  so the Spinel row has an opponent of its own kind.
- Nuitka 4.4.4 and mypyc (mypy 2.5.0) compile full Python against libpython; they are the
  counterparts to a whole-language compiler, which Ruby does not have today (Natalie is closest).

## Not installed, and why

- **Natalie** ([natalie-lang/natalie](https://github.com/natalie-lang/natalie)): now an AOT
  compiler written in Ruby with a Rust runtime and an LLVM backend, aiming at Ruby 4.0. The build
  needs Nix (`nix develop`), and its `lib/` has no `json`, `openssl`, `uri` or `erb`, so the web
  suite would not load. Its pitch is OS-thread parallelism, not single-thread speed.
- **mruby 4.1.1** (Homebrew): no Onigmo regexp, JSON, OpenSSL or URI in core; the web suite needs
  third-party mrbgems for each, which breaks the standard-library rule.
- **Artichoke** ([artichoke/artichoke](https://github.com/artichoke/artichoke)): Rust on an mruby
  core, active but far from the stdlib these workloads need (OpenSSL, JSON, ERB).
- **Konpeito 0.10.0** ([rubygems](https://rubygems.org/gems/konpeito)): a gradually typed AOT
  compiler that turns Ruby into CRuby C extensions through LLVM, or JARs. Compiling the
  workloads into C extensions would be the Ruby analog of mypyc or Cython on the Python side;
  borderline for a "standard library only" suite, so not pursued.
- **Sorbet Compiler**: shelved by Stripe.

## Suggested CONFIGS entries (for the measurement agent)

```python
ALT = os.path.join(ROOT, "opt")
"spinel-web":         {"lang": "ruby", "cmd": [os.path.join(ALT, "spinel-web.sh")]},      # web only
"spinel-web-O3":      {"lang": "ruby", "cmd": [os.path.join(ALT, "spinel-web-O3.sh")]},   # web only
"spinel-awfy":        {"lang": "ruby", "cmd": [os.path.join(ALT, "spinel-awfy.sh")]},     # awfy only
"monoruby":           {"lang": "ruby", "cmd": [os.path.join(ALT, "src-alt/monoruby/target/release/monoruby")]},
"truffleruby-native": {"lang": "ruby", "cmd": [os.path.join(ALT, "truffleruby-40.1.1-macos-aarch64/bin/ruby"), "-rerb"]},
"truffleruby-jvm":    {"lang": "ruby", "cmd": [os.path.join(ALT, "truffleruby-jvm-40.1.1-macos-aarch64/bin/ruby"), "-rerb"]},
"jruby-10.1":         {"lang": "ruby", "cmd": ["/opt/homebrew/bin/jruby", "-rerb"]},
"zruby":              {"lang": "ruby", "cmd": [os.path.join(ALT, "zruby-fast/bin/zruby"), "-rerb"]},  # web minus RequestParse; awfy needs opt/awfy-somrandom
"pypy-3.12":          {"lang": "python", "cmd": [os.path.join(ALT, "pypy3.12-v8.1.1-macos_arm64/bin/pypy3")]},
"graalpy-native":     {"lang": "python", "cmd": [os.path.join(ALT, "graalpy3.13-25.6.5.1-macos-aarch64/bin/graalpy")]},
```

`-rerb` only preloads the `erb` library, so the source under test is unchanged; giving CRuby the
same flag would be harmless. A cleaner fix for all configs is `require "erb"` in
`web/ruby/workloads.rb` (CRuby behaves the same) and `SomRandom` in the AWFY Ruby port, the same
kind of rename as `SomSet`; both are the measurement agent's call.

Things to flag in any published table: Spinel is a subset compiler and ran a copy of the
workloads with two edits (one of them only to work around a Spinel bug); monoruby, TruffleRuby,
JRuby and ZRuby are separate implementations and belong in their own rows next to PyPy and
GraalPy, never in place of CRuby; and JIT VMs on the JVM or Graal need longer warm-up than
`run.py` gives.
