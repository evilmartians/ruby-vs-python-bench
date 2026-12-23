# Loops k-nucleotide's frequency() for a sampler. Usage: ruby --zjit knuc_loop.rb SECONDS < fasta
def frequency(seq, length)
  frequencies = Hash.new(0)
  ns          = seq.length + 1 - length
  for i in (0 ... ns)
    frequencies[seq[i, length]] += 1
  end
  [ns, frequencies]
end
seq = String.new
line = STDIN.gets while line !~ /^>THREE/
line = STDIN.gets
while (line !~ /^>/) & line do
  seq << line.chomp
  line = STDIN.gets
end
seq = seq[0, 400_000]
t = Process.clock_gettime(Process::CLOCK_MONOTONIC) + Float(ARGV[0])
frequency(seq, 12) while Process.clock_gettime(Process::CLOCK_MONOTONIC) < t
