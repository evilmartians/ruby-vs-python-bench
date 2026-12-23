#!/bin/sh
# Usage: research/sessionsign/fips_compare.sh BUILD CONF
# Runs fips_compare.rb with build-fips/BUILD/openssl.bundle under
# OPENSSL_CONF=build-fips/CONF. Builds named base* load lib/ from
# openssl-gem-master, the others from openssl-gem.
cd "$(dirname "$0")"
B=$1; C=$2
case $B in
  base*) LIB=openssl-gem-master/lib ;;
  *) LIB=openssl-gem/lib ;;
esac
OPENSSL_CONF=$PWD/build-fips/$C exec ../../opt/ruby-master-fresh/bin/ruby \
  -I $LIB -I build-fips/$B fips_compare.rb
