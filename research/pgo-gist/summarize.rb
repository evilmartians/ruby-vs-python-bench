# Ratio tables from results.txt (headline_pgo.sh's progress log).
# Ratio = -O3 time / build time, computed within each round, then the geometric mean.
t = Hash.new { |h, k| h[k] = {} }
File.foreach(ARGV[0] || "results.txt") do |l|
  next unless l =~ /pgo (\S+) ruby-master-(\S+) (\S+) r(\d+): Average of last 20, non-warmup iters: (\d+)ms/
  t[[$1, $3, $4.to_i]][$2] = $5.to_f
end
gm = ->(a) { Math.exp(a.sum { Math.log(_1) } / a.size) }
benches = t.keys.map(&:first).uniq
modes = %w[interp yjit zjit]
ratio = ->(k, num, den) { t[k][num] / t[k][den] if t[k][num] && t[k][den] }
puts "| Mode | LTO vs -O3 | PGO+LTO vs -O3 | PGO+LTO vs LTO |", "|---|---|---|---|"
modes.each do |m|
  cells = [%w[fresh lto], %w[fresh pgo], %w[lto pgo]].map do |num, den|
    r = t.keys.select { _1[1] == m }.map { ratio.(_1, num, den) }.compact
    format("%.2fx (faster in %d of %d)", gm.(r), r.count { _1 > 1 }, r.size)
  end
  puts "| #{m} | #{cells.join(' | ')} |"
end
puts "", "PGO+LTO vs -O3 per benchmark:", "| Benchmark | interp | yjit | zjit |", "|---|---|---|---|"
benches.each do |b|
  puts "| #{b} | " + modes.map { |m|
    format("%.2fx", gm.(t.keys.select { _1[0] == b && _1[1] == m }.map { ratio.(_1, "fresh", "pgo") }.compact))
  }.join(" | ") + " |"
end
