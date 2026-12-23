#!/usr/bin/env bash
# The three text tests read fasta output, as on the Benchmarks Game:
# k-nucleotide 25M, reverse-complement 100M, regex-redux 5M (1.3 GB in all).
set -eu; cd "$(dirname "$0")"; mkdir -p input
RUBY=${RUBY:-../opt/ruby-master/bin/ruby}
for n in 5000000 25000000 100000001; do
  [ -s input/fasta$n.txt ] || "$RUBY" --yjit -W0 programs/fasta-ruby-6.rb $n > input/fasta$n.txt
done
ls -la input
