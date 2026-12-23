#!/bin/sh
# Usage: research/sessionsign/run_gem_tests.sh BUILD [test files...]
# Runs ruby/openssl's test suite against research/sessionsign/build/BUILD
# (or $BUILDDIR/BUILD; for FIPS set OPENSSL_CONF and TEST_RUBY_OPENSSL_FIPS_ENABLED=true).
# Builds named base* load lib/ from the master worktree (openssl-gem-master),
# every other build loads lib/ from the patched branch (openssl-gem).
cd "$(dirname "$0")"
B=$1; shift
case $B in
  base*) LIB=openssl-gem-master/lib ;;
  *) LIB=openssl-gem/lib ;;
esac
R=../../opt/ruby-master-fresh/bin/ruby
FILES=${*:-openssl-gem/test/openssl/test_*.rb}
exec taskpolicy -b nice -n 19 $R -W:no-experimental -I $LIB -I ${BUILDDIR:-build}/$B \
  -I ../../src/ruby-fresh/tool/lib -I openssl-gem/test/openssl -e '
  require "openssl"
  so = $LOADED_FEATURES.grep(/openssl\.bundle/).first
  abort "loaded #{so}" unless so.match?(%r{/research/sessionsign/build[^/]*/})
  warn "bundle: #{so} (#{OpenSSL::OPENSSL_LIBRARY_VERSION})"
  ARGV.each { |f| require File.expand_path(f) }' $FILES
