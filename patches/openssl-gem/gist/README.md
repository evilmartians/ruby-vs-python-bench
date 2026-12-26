# OpenSSL::HMAC one-shot measurements

Scripts behind the numbers in [ruby/openssl#1205](https://github.com/ruby/openssl/issues/1205). Each one runs against two builds of the
extension, ruby/openssl master and the one-shot version, given by load path:

```sh
# build each tree: cd <tree> && mkdir build && cd build && ruby ../ext/openssl/extconf.rb && make
gem install benchmark_driver
benchmark-driver hmac_oneshot.bench.yml \
  -e "master::$(command -v ruby) -I master/lib -I master/build" \
  -e "patched::$(command -v ruby) -I patched/lib -I patched/build"
benchmark-driver hmac_varied.bench.yml -e ... -e ...    # same -e options

ruby -I patched/lib -I patched/build fuzz_oneshot.rb    # prints "ok 11400 cases"

gem install activesupport:8.1.4.1 roda sinatra rack-session:2.1.1
ruby --yjit -I master/lib -I master/build frameworks_bench.rb
ruby --yjit -I patched/lib -I patched/build frameworks_bench.rb
```

- `hmac_oneshot.bench.yml`: HMAC-SHA256 of a 144-byte message with a 50-byte key, through each
  class method, a keyed instance's `dup`, and `HMAC.new`.
- `hmac_varied.bench.yml`: the same with a different key and message on every call.
- `fuzz_oneshot.rb`: compares the class methods with `HMAC.new(key, md).update(data).digest` on
  random inputs, and prints the error class for each invalid-argument case. Run it on both builds
  and compare the error lines.
- `frameworks_bench.rb`: HMAC as Rails 8.1, Rails main, rack-session, rack-protection, Roda and
  Sinatra call it, plus whole Roda and Sinatra requests. One line per case, nanoseconds per call.
