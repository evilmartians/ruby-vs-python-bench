#!/bin/zsh
# Review follow-up for the openssl gem HMAC one-shot (December 23, 2026).
#   time_hmac_review.sh LIB...   LIB: ossl4 | ossl365 | libressl, run in the order given
# For each library: benchmark-driver on 1-hmac-oneshot.bench.yml and .varied.bench.yml,
# master (be6d828) and patched under the interpreter, --yjit and --zjit, 5 rounds, then
# hmac_concurrency_run.rb (Ractors and processes at 1, 4 and 8 workers), 5 rounds.
# A stage doesn't start after $STOP_AT (HHMM, default 1435).
cd ${0:A:h}
R=../../opt/ruby-master-fresh/bin/ruby
BR=/opt/homebrew/opt/ruby/bin/ruby
S=../sessionsign
P=../../patches/openssl-gem
export QUIET_SLEEP=20 RUN_DURATION=1 PAUSE_FILE=$PWD/out/.pause
# The background load on this machine sat near 4.5 (mediaanalysisd and others), so after
# 3 minutes without three checks under 3 a round accepts three checks under 5.
export QUIET_LOAD=3 QUIET_MAX_WAIT=${QUIET_MAX_WAIT:-180} QUIET_FALLBACK_LOAD=${QUIET_FALLBACK_LOAD:-5}
STOP_AT=${STOP_AT:-1435}
late() { [[ $(date +%H%M) -ge $STOP_AT ]] && { echo "$(date) skip $1: past $STOP_AT"; return 0; }; return 1 }
for lib in $@; do
  case $lib in
    ossl4) mb=base-ossl4; pb=patched-ossl4 ;;
    ossl365) mb=base; pb=patched ;;
    libressl) mb=base-libressl; pb=patched-libressl ;;
  esac
  M="-I$S/openssl-gem-master/lib -I$S/build/$mb"
  N="-I$S/openssl-gem/lib -I$S/build/$pb"
  late "bd $lib" && exit 0
  echo "$(date) start bd $lib"
  $BR bdrun.rb out/review-$lib-bd.md 5 \
    "master::$R $M" "patched::$R $N" \
    "master-yjit::$R --yjit $M" "patched-yjit::$R --yjit $N" \
    "master-zjit::$R --zjit $M" "patched-zjit::$R --zjit $N" \
    -- $P/1-hmac-oneshot.bench.yml $P/1-hmac-oneshot.varied.bench.yml > out/review-$lib-bd.stdout 2>&1
  late "conc $lib" && exit 0
  echo "$(date) start conc $lib"
  $BR hmac_concurrency_run.rb out/review-$lib-conc.md 5 3 hexdigest \
    "master::$R $M" "patched::$R $N" > out/review-$lib-conc.stdout 2>&1
done
echo "$(date) done"
