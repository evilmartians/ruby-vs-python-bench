#!/usr/bin/env bash
# Instructions retired per division for a matrix of operand sizes (decimal digits),
# under several division policies. Prints one TSV row per size.
#   matrix.sh RUBY "label:ENV=..;ENV=.. label2:..." [sizes file]
# Each policy is a label and a list of environment settings for the experiment build
# (RB_GMPDIV_MODE, RB_GMPDIV_K, RB_GMPCONV_FAST); use "label:" for none.
# Sizes are lines "XDIGITS YDIGITS ITERATIONS".
R=$1; POLICIES=$2; SIZES=${3:-$(dirname "$0")/sizes.txt}; D=$(cd "$(dirname "$0")" && pwd)
printf "x_digits\ty_digits\txn\tyn\tqn"
for p in $POLICIES; do printf "\t%s" "${p%%:*}"; done; echo
while read -r X Y N; do
  [ -z "$X" ] && continue; case $X in \#*) continue;; esac
  xn=$(( (X * 3322 / 1000 + 31) / 32 )); yn=$(( (Y * 3322 / 1000 + 31) / 32 ))
  printf "%s\t%s\t%s\t%s\t%s" "$X" "$Y" "$xn" "$yn" $(( xn - yn + 1 ))
  for p in $POLICIES; do
    envs=${p#*:}
    v=$(env ${envs//;/ } "$D/icount.sh" "$R" "$X" "$Y" "$N")
    printf "\t%s" "$v"
  done
  echo
done < "$SIZES"
