# Tables for time_hmac_review.sh: ruby review_tables.rb out/review-LIB-bd.md.log
# Reads the last bdrun.rb session in the log (executables master, patched, master-yjit,
# patched-yjit, master-zjit, patched-zjit) and prints µs per call (median of the rounds'
# i/s) for master and patched in each mode, with master/patched, and each mode's range
# of per-round ratios.
log = ARGV[0]
txt = File.read(log)
txt = txt[txt.rindex("== ")..]
head = txt.lines.first
names = eval(head[/\[".*?"\]/]).map { _1.split("::", 2)[0] }
def parse_num(s)
  m = s.strip.match(/\A([\d.]+)([kMGT]?)\z/) or return nil
  m[1].to_f * { "" => 1, "k" => 1e3, "M" => 1e6, "G" => 1e9, "T" => 1e12 }[m[2]]
end
vals = Hash.new { |h, k| h[k] = Hash.new { |h2, k2| h2[k2] = [] } }
txt.each_line do |line|
  next unless line.start_with?("|") && !line.start_with?("|:")
  cells = line.split("|").map(&:strip).reject(&:empty?)
  bench = cells.shift
  nums = cells.map { parse_num(_1) }
  next if nums.empty? || nums.any?(&:nil?)
  nums.each_with_index { |v, i| vals[bench][names[i]] << v }
end
uptimes = txt.lines.grep(/^quiet/).map { "#{_1[/load averages?: ([\d.]+)/, 1]}#{_1[/\(< ([\d.]+)\)/] ? " (threshold #{$1})" : ""}" }
med = ->(a) { s = a.sort; s.size.odd? ? s[s.size / 2] : (s[s.size / 2 - 1] + s[s.size / 2]) / 2.0 }
us = ->(ips) { format("%.2f", 1e6 / ips) }
modes = [["interp", "master", "patched"], ["yjit", "master-yjit", "patched-yjit"], ["zjit", "master-zjit", "patched-zjit"]]
puts "# #{File.basename(log, '.md.log')}: µs per call, median of #{vals.values.first.values.first.size} rounds"
puts "1-minute load at round starts: #{uptimes.join(', ')}"
puts
puts "| benchmark | " + modes.map { |m, _, _| "#{m} master | #{m} patched | #{m} speedup" }.join(" | ") + " |"
puts "|---|" + (["---:"] * 9).join("|") + "|"
vals.each do |bench, by|
  cells = modes.map do |_, a, b|
    ma, mb = med.(by[a]), med.(by[b])
    "#{us.(ma)} | #{us.(mb)} | #{format('%.2fx', mb / ma)}"
  end
  puts "| #{bench} | #{cells.join(' | ')} |"
end
puts
puts "per-round speedup ranges (patched i/s / master i/s):"
vals.each do |bench, by|
  r = modes.map { |m, a, b| per = by[a].zip(by[b]).map { |x, y| y / x }; "#{m} #{format('%.2f-%.2f', per.min, per.max)}" }
  puts "  #{bench}: #{r.join(', ')}"
end
