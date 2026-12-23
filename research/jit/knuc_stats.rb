# frozen_string_literal: false
# k-nucleotide's hot function from benchmarksgame/programs/knucleotide-ruby-1.rb, run
# without fork so JIT stats cover the work. Usage: ruby --zjit-stats-quiet knuc_stats.rb < fasta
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
frequency(seq, 2)
RubyVM::ZJIT.reset_stats! if defined?(RubyVM::ZJIT) && RubyVM::ZJIT.enabled? && RubyVM::ZJIT.stats_enabled?
RubyVM::YJIT.reset_stats! if defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled? && RubyVM::YJIT.stats_enabled?
r = %w(ggt ggta ggtatt ggtattttaatt ggtattttaatttatagt).map { |s| frequency(seq, s.length)[1][s] }
p r
$stderr.puts RubyVM::ZJIT.stats_string if defined?(RubyVM::ZJIT) && RubyVM::ZJIT.enabled? && RubyVM::ZJIT.stats_enabled?
$stderr.puts RubyVM::YJIT.stats_string if defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled? && RubyVM::YJIT.stats_enabled?
