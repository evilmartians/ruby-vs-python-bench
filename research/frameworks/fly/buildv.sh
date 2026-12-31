#!/bin/bash
# buildv.sh <name>...: configure, build and install /data/v/<name>/ruby like vm.sh's o3 build
for v in "$@"; do
  b=/data/v/$v/b; rm -rf $b; mkdir -p $b; cd $b
  /data/v/$v/ruby/configure --prefix=/data/v/$v/opt --enable-yjit --enable-zjit --disable-install-doc > configure.log 2>&1 || { echo "configure $v FAILED"; continue; }
  make -j8 > make.log 2>&1 || { echo "make $v FAILED"; tail -5 make.log; continue; }
  make install > install.log 2>&1 || { echo "install $v FAILED"; continue; }
  echo "built $v: $(/data/v/$v/opt/bin/ruby -v)"
done
