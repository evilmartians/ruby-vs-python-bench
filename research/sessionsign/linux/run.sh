#!/bin/zsh
# The HMAC one-shot patch on Linux, where most servers run, in official Docker ruby images:
#   ruby:3.4-bookworm  Debian 12, OpenSSL 3.0.x (also Ubuntu 22.04 and 24.04's major version)
#   ruby:4.0-trixie    Debian 13, OpenSSL 3.5.x
# For each image: build ruby/openssl master (be6d828) and the patched branch against the image's
# own libssl, run each tree's test suite, the one-shot fuzz on the patched build, the
# benchmark-driver file from patches/openssl-gem/, and frameworks/bench.rb (Rails, Sinatra, Roda).
# Usage: linux/run.sh [image ...]      Output: linux/out/<tag>-*.txt
H=${0:A:h}; SS=$H/..; P=$H/../../../patches/openssl-gem
O=${OUT:-$H/out}; mkdir -p $O
imgs=($@); (( $#imgs )) || imgs=(ruby:3.4-bookworm ruby:4.0-trixie)
for img in $imgs; do
  tag=${img//[:\/]/-}
  docker run --rm -e TAG=$tag \
    -v $SS/openssl-gem:/src/patched:ro -v $SS/openssl-gem-master:/src/master:ro \
    -v $SS/fuzz_oneshot.rb:/src/fuzz_oneshot.rb:ro -v $SS/frameworks/bench.rb:/src/bench.rb:ro \
    -v $P/1-hmac-oneshot.bench.yml:/src/bench.yml:ro -v $H/inner.sh:/src/inner.sh:ro \
    -v $O:/out $img bash /src/inner.sh
done
