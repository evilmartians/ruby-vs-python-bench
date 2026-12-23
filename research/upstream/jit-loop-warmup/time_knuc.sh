#!/bin/zsh
# Wall-clock check of the k-nucleotide port on one worker (Etc.nprocessors forced to 1 by onecpu.rb),
# 5M-nucleotide input, 5 rounds, configs in a fixed rotated order. Prints seconds per run.
B=~/Projects/ruby-vs-python-bench; R=$B/opt/ruby-master-fresh/bin/ruby; H=${0:A:h}
cd $B/benchmarksgame
cfgs=("" "--yjit" "--yjit --yjit-call-threshold=1" "--zjit" "--zjit --zjit-call-threshold=1")
echo "load at start: $(sysctl -n vm.loadavg)"
for round in 1 2 3 4 5; do
  for cfg in "${cfgs[@]}"; do
    s=$(perl -MTime::HiRes=time -e 'print time')
    $R ${=cfg} -r$H/onecpu.rb variants/knucleotide-ruby-py3port.rb < input/fasta5000000.txt > /dev/null
    e=$(perl -MTime::HiRes=time -e 'print time')
    printf "round %d [%s] %.2f s\n" $round "${cfg:-interp}" $(( e - s ))
  done
done
echo "load at end: $(sysctl -n vm.loadavg)"
