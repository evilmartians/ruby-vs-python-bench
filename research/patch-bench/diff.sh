#!/usr/bin/env bash
# Differential check, not a benchmark: run a script on stock master (opt/ruby-master-fresh, the
# interpreter, as reference) and on a patched ruby in five modes, and compare outputs byte for byte.
# Usage: diff.sh <patched ruby> <script> [out prefix]
set -u
B=$(cd "$(dirname "$0")/../.." && pwd)
P=$1; S=$2; O=${3:-$B/research/patch-bench/out/diff-$(basename "$S" .rb)}
REF=$O.ref.txt
taskpolicy -b $B/opt/ruby-master-fresh/bin/ruby "$S" > "$REF" 2>&1
echo "reference: $(wc -l < "$REF") lines, $(shasum "$REF" | cut -c1-12)"
for m in "" "--yjit" "--zjit" "--yjit --yjit-call-threshold=2" "--zjit --zjit-call-threshold=2"; do
  f=$O.$(echo "x$m" | tr -c 'a-z0-9=\n' '_').txt
  taskpolicy -b $P $m "$S" > "$f" 2>&1
  if cmp -s "$REF" "$f"; then echo "  [$m] identical"; else echo "  [$m] DIFFERS ($f)"; fi
done
