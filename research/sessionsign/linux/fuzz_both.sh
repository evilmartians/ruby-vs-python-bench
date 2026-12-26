# Runs inside a ruby image: builds ruby/openssl master and the patched tree, runs fuzz_oneshot.rb on
# both and diffs the output (error classes included). Mounts as in run.sh, output in /out (out-fuzz/).
set -e
for v in master patched; do
  cp -r /src/$v /w-$v; mkdir /b-$v
  (cd /b-$v && ruby /w-$v/ext/openssl/extconf.rb > /dev/null 2>&1 && make -j"$(nproc)" > /dev/null 2>&1)
  ruby -I/w-$v/lib -I/b-$v -ropenssl -e 'print OpenSSL::OPENSSL_LIBRARY_VERSION, " ", (OpenSSL::HMAC.method(:hexdigest).source_location ? "Ruby" : "C"), "\n"'
  ruby -I/w-$v/lib -I/b-$v /src/fuzz_oneshot.rb > /out/$TAG-fuzz-$v.txt 2>&1
done
diff /out/$TAG-fuzz-master.txt /out/$TAG-fuzz-patched.txt && echo "$TAG: identical"
tail -1 /out/$TAG-fuzz-master.txt
