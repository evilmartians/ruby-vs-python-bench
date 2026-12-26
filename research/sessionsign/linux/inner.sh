# Runs inside the container; see run.sh.
set -e
O=/out/$TAG
{ uname -m; openssl version; ruby -v; nproc; } > $O-versions.txt
gem install --no-document benchmark_driver test-unit test-unit-ruby-core prime \
  activesupport:8.1.4.1 roda sinatra rack-session:2.1.1 > $O-gems.txt 2>&1
for v in master patched; do
  cp -r /src/$v /w-$v; mkdir /b-$v
  (cd /b-$v && ruby /w-$v/ext/openssl/extconf.rb > build.log 2>&1 && make -j"$(nproc)" >> build.log 2>&1)
  ruby -I/w-$v/lib -I/b-$v -ropenssl -e 'so = $LOADED_FEATURES.grep(/openssl\.so/).first
    abort "loaded #{so}" unless so.start_with?("/b-")
    puts "#{so} #{OpenSSL::OPENSSL_LIBRARY_VERSION} hexdigest in #{OpenSSL::HMAC.method(:hexdigest).source_location ? "Ruby" : "C"}"' >> $O-versions.txt
  ruby -W:no-experimental -I/w-$v/lib -I/b-$v -I/w-$v/test/openssl \
    -e 'ARGV.each { |f| require f }' /w-$v/test/openssl/test_*.rb > $O-tests-$v.txt 2>&1 || true
  tail -2 $O-tests-$v.txt
done
ruby -I/w-patched/lib -I/b-patched /src/fuzz_oneshot.rb > $O-fuzz.txt 2>&1 || true
tail -1 $O-fuzz.txt
benchmark-driver /src/bench.yml --repeat-count 5 --repeat-result median \
  -e "master::$(command -v ruby) -I/w-master/lib -I/b-master" -e "patched::$(command -v ruby) -I/w-patched/lib -I/b-patched" \
  > $O-bench.txt 2>&1 || true
cat $O-bench.txt
for r in 1 2 3; do
  order="master patched"; [ $((r % 2)) = 0 ] && order="patched master"
  for v in $order; do
    ruby --yjit -I/w-$v/lib -I/b-$v /src/bench.rb > $O-frameworks-$v-$r.txt 2>&1
  done
done
echo "$TAG done"
