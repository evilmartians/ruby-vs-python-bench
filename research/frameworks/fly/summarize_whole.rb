# Whole-machine table from results/whole.txt: median over rounds of rps and latency, PSS memory, rps per GB of PSS.
runs = Hash.new { |h, k| h[k] = [] }; mem = Hash.new { |h, k| h[k] = [] }
File.foreach(ARGV[0] || File.join(__dir__, "results/whole.txt")) do |l|
  if l =~ /whole (\S+) c(\d+) r\d+ .*rps=([\d.]+) p50=([\d.]+) p90=([\d.]+) p99=([\d.]+).*http_errors=(\d+)/
    runs[[$1, $2.to_i]] << [$3.to_f, $4.to_f, $6.to_f, $7.to_i]
  elsif l =~ /whole (\S+) r\d+ rss .*pss (\d+) MB/
    mem[$1] << $2.to_f
  end
end
med = ->(a) { s = a.sort; s[s.size / 2] }
configs = runs.keys.map(&:first).uniq
[32, 64].each do |c|
  puts "concurrency #{c}:  config                rps    p50 ms  p99 ms  errors  PSS MB  rps/GB"
  configs.each do |cfg|
    r = runs[[cfg, c]]; next if r.empty?
    rps = med[r.map { _1[0] }]; pss = mem[cfg].empty? ? nil : med[mem[cfg]]
    puts "                   %-20s %6.0f  %6.1f  %6.1f  %6d  %6s  %6s" % [cfg, rps, med[r.map { _1[1] }], med[r.map { _1[2] }], r.sum { _1[3] },
      pss ? pss.round : "-", pss ? (rps / pss * 1024).round : "-"]
  end
end
