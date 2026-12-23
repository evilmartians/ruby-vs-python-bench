#!/usr/bin/env bash
# Optimized ZJIT HIR of the call sites in hir.rb, and machine-code sizes from --zjit-perf.
# Usage: hir.sh LABEL RUBY  -> out/hir-LABEL.txt
L=$1; R=$2; D=$(cd "$(dirname "$0")" && pwd)
O=$D/out/hir-$L.txt
$R --zjit --zjit-call-threshold=2 --zjit-dump-hir $D/hir.rb 2>&1 |
  awk '/^Optimized HIR:/{next} /^fn /{p = ($0 ~ /^fn block in <main>@.*hir.rb:([5-9]|10):/)} p' > $O
{
echo "== HIR instructions per call site (lines starting with two spaces)"
awk '/^fn /{f=$NF; sub(/.*hir.rb:/, "line ", f)} /^  /{n[f]++} END{for (k in n) print k, n[k]}' $O | sort -k2n
echo "== machine code bytes per call site (--zjit-perf map)"
pid=$($R --zjit --zjit-call-threshold=2 --zjit-perf -e 'puts $$; load ARGV[0]' $D/hir.rb)
grep 'hir.rb' /tmp/perf-$pid.map | perl -ne '@f = split; $f[-1] =~ s/.*hir.rb:/line /; printf "%s %d\n", $f[-1], hex($f[1])' | sort -k2n
rm -f /tmp/perf-$pid.map
} >> $O
