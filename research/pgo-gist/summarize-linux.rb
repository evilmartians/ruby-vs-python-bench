d = Hash.new { |h,k| h[k] = {} }
File.foreach(ARGV[0]) do |l|
  next unless l =~ /\| (\S+) (\S+) (\S+) r(\d+): .* (\d+)ms/
  d[[$1,$3,$4.to_i]][$2] = $5.to_f
end
gm = ->(a) { Math.exp(a.sum { Math.log(_1) } / a.size) }
benches = d.keys.map(&:first).uniq; modes = %w[interp yjit zjit]
pairs = [%w[lto o3], %w[pgo o3], %w[pgo-lto o3], %w[pgo-lto lto]]
puts "mode   " + pairs.map { |a,b| "#{a} vs #{b}".ljust(20) }.join
modes.each do |m|
  row = pairs.map do |a,b|
    r = d.select { |k,_| k[1]==m }.values.select { _1[a] && _1[b] }.map { _1[b]/_1[a] }
    "%.3fx (%d/%d)" % [gm[r], r.count { _1 > 1 }, r.size]
  end
  puts m.ljust(7) + row.map { _1.ljust(20) }.join
end
puts "\nper bench, pgo-lto vs o3 (interp/yjit/zjit); pgo vs o3"
benches.each do |b|
  f = ->(a) { modes.map { |m| r = (1..9).map { d[[b,m,_1]] }.compact.select { _1[a] && _1["o3"] }.map { _1["o3"]/_1[a] }; r.empty? ? "-" : "%.2f" % gm[r] }.join("/") }
  puts "#{b.ljust(14)} #{f["pgo-lto"]}   #{f["pgo"]}"
end
