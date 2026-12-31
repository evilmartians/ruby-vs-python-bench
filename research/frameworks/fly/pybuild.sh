#!/bin/bash
# pybuild.sh <jit|ft|tc>: Python 3.15.3 into /data/lang/py-<variant>: the official-image recipe (PGO + LTO) plus one option
set -u
v=$1; V=3.15.3; P=/data/lang/py-$v; mkdir -p /data/lang; cd /data/lang
apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq build-essential libsqlite3-dev libssl-dev zlib1g-dev libbz2-dev libreadline-dev libffi-dev liblzma-dev uuid-dev libgdbm-dev libncurses-dev curl lsb-release wget gnupg > apt-$v.log 2>&1 || { echo apt FAILED; exit 1; }
if [ $v != ft ]; then wget -qO llvm.sh https://apt.llvm.org/llvm.sh && bash llvm.sh 21 > llvm-$v.log 2>&1 || { echo llvm FAILED; tail -5 llvm-$v.log; exit 1; }; fi
[ -f Python-$V.tar.xz ] || curl -fsSLO https://www.python.org/ftp/python/$V/Python-$V.tar.xz
rm -rf src-$v $P; mkdir src-$v; tar xf Python-$V.tar.xz -C src-$v --strip-components=1; cd src-$v
case $v in
  jit) set -- --enable-experimental-jit=yes-off ;;
  ft)  set -- --disable-gil ;;
  tc)  export PATH=/usr/lib/llvm-21/bin:$PATH CC=clang-21 AR=llvm-ar-21 LLVM_PROFDATA=llvm-profdata-21 LLVM_AR=llvm-ar-21; set -- --with-tail-call-interp ;;
esac
./configure --prefix=$P --enable-optimizations --with-lto "$@" --enable-option-checking=fatal > configure.log 2>&1 || { echo configure FAILED; tail -5 configure.log; exit 1; }
make -j$(nproc) > make.log 2>&1 || { echo make FAILED; tail -20 make.log; exit 1; }
make install > install.log 2>&1 || { echo install FAILED; exit 1; }
echo "built $v: $(ls $P/bin/python3*[0-9t] | head -3 | tr '\n' ' ') $($P/bin/python3 -VV 2>/dev/null || $P/bin/python3t -VV)"
tar czf /data/lang/py-$v.tgz -C / data/lang/py-$v && echo packed
