# Rebuild a bdrun.rb summary from its .log: ruby summarize.rb OUT.md.log
# (the log holds every round's benchmark-driver output and the uptime lines).
log = ARGV[0]
txt = File.read(log)
head = txt.lines.grep(/^== /).last
execs = eval(head[/\[".*?"\]/])
txt = txt[txt.rindex("== ")..]
names = execs.map { _1.split("::", 2)[0] }
def parse_num(s)
  m = s.strip.match(/\A([\d.]+)([kMGT]?)\z/) or return nil
  m[1].to_f * { "" => 1, "k" => 1e3, "M" => 1e6, "G" => 1e9, "T" => 1e12 }[m[2]]
end
vals = Hash.new { |h, k| h[k] = Hash.new { |h2, k2| h2[k2] = [] } }
uptimes = txt.lines.grep(/^quiet/).map { _1.sub(/\Aquiet: /, "").strip }
txt.each_line do |line|
  next unless line.start_with?("|") && !line.start_with?("|:")
  cells = line.split("|").map(&:strip).reject(&:empty?)
  bench = cells.shift
  nums = cells.map { parse_num(_1) }
  next if nums.empty? || nums.any?(&:nil?)
  nums.each_with_index { |v, i| vals[bench][names[i]] << v }
end
rounds = vals.values.first.values.first.size
med = ->(a) { s = a.sort; s.size.odd? ? s[s.size / 2] : (s[s.size / 2 - 1] + s[s.size / 2]) / 2.0 }
fmt = ->(v) { v >= 1e6 ? format("%.3fM", v / 1e6) : v >= 1e3 ? format("%.1fk", v / 1e3) : format("%.2f", v) }
out = +""
out << "# #{File.basename(log, '.log')}\n"
out << "executables: #{execs.join(' ; ')}\n"
out << "#{head.strip}\n#{rounds} benchmark-driver runs; medians of i/s\nuptime before each run:\n"
uptimes.each { out << "  #{_1}\n" }
hd = names.map { "#{_1} i/s" } + names[1..].map { "#{_1}/#{names[0]}" }
out << "\n| benchmark | #{hd.join(' | ')} | range of #{names[1]}/#{names[0]} over runs |\n|---|#{(['---:'] * hd.size).join('|')}|---|\n"
vals.each do |bench, by|
  m = names.map { med.(by[_1]) }
  ratios = names[1..].map { |n| format("%.2fx", med.(by[n]) / m[0]) }
  per = by[names[0]].zip(by[names[1]]).map { |a, b| b / a }
  out << "| #{bench} | #{m.map(&fmt).join(' | ')} | #{ratios.join(' | ')} | #{format('%.2f-%.2f', per.min, per.max)} |\n"
end
out << "\nraw i/s per run:\n"
vals.each { |bench, by| by.each { |n, a| out << "  #{bench} #{n}: #{a.map(&fmt).join(' ')}\n" } }
File.write(log.sub(/\.log\z/, ""), out)
puts out
