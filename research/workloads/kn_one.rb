require_relative "kn_lib"
seq = File.open(ARGV[0], "rb") { |f| read_sequence(f, "THREE") }
rf = [[1, %w[G A T C].map { |s| str_to_bits(s) }], [2, %w[G A T C].product(%w[G A T C]).map(&:join).map { |s| str_to_bits(s) }]] + %w[GGT GGTA GGTATT GGTATTTTAATT GGTATTTTAATTTATAGT].map { |s| [s.size, [str_to_bits(s)]] }
n = seq.bytesize / 10
t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
r = count_frequencies(seq, rf, n, 2 * n)
printf("one partition (%d bytes): %.2f s\n", n, Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0)
