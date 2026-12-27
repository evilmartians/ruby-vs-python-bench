# Prints the cost-per-request table from results/progress.txt: median of rounds per config and endpoint.
d = Hash.new { |h, k| h[k] = [] }
File.foreach(ARGV[0] || File.join(__dir__, "results/progress.txt")) do |l|
  next unless l =~ /single (\S+) (\w+) r\d+ .*rps=([\d.]+) p50=([\d.]+) p90=([\d.]+) p99=([\d.]+).*http_errors=(\d+)/
  d[[$1, $2]] << { rps: $3.to_f, p50: $4.to_f, p99: $6.to_f, err: $7.to_i }
end
med = ->(a) { s = a.sort; s[s.size / 2] }
configs = d.keys.map(&:first).uniq
puts "endpoint  " + configs.map { _1.ljust(24) }.join + "  rails-pgo / django"
%w[index show api post].each do |e|
  row = configs.map { |c| r = d[[c, e]]; "%6.0f rps %5.2f ms (%d)" % [med[r.map { _1[:rps] }], med[r.map { _1[:p50] }], r.sum { _1[:err] }] }
  dj = med[d[["django-sync-1", e]].map { _1[:rps] }]; o3 = med[d[["rails-o3-0x1", e]].map { _1[:rps] }]; pgo = med[d[["rails-pgo-lto-0x1", e]].map { _1[:rps] }]
  puts e.ljust(10) + row.map { _1.ljust(24) }.join + "  o3 %.2fx, pgo %.2fx" % [o3 / dj, pgo / dj]
end
# weighted mix 60/25/10/5 from per-endpoint mean time
w = { "index" => 0.60, "show" => 0.25, "api" => 0.10, "post" => 0.05 }
configs.each { |c| t = w.sum { |e, f| f / med[d[[c, e]].map { _1[:rps] }] }; puts "mix-equivalent #{c}: #{(1 / t).round} rps" }
