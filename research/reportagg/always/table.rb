# Joins out/insns-*.tsv into one table: per mode and case, instructions per op for each label,
# and the change against the mean of stock and stock2.
labels = ARGV.empty? ? %w[stock stock2 withjit alwaysA alwaysB] : ARGV
d = Hash.new { |h, k| h[k] = {} }
labels.each do |l|
  next unless File.exist?("out/insns-#{l}.tsv")
  File.foreach("out/insns-#{l}.tsv") { |line| _, m, c, v = line.split("\t"); d[[m, c]][l] = v.to_i }
end
order = %w[interp --yjit --zjit]
d.keys.sort_by { |m, c| [order.index(m), c] }.each do |m, c|
  r = d[[m, c]]; base = (r["stock"] + r.fetch("stock2", r["stock"])) / 2.0
  cells = labels.drop(2).map { |l| r[l] ? format("%8d %+6.1f%%", r[l], (r[l] - base) / base * 100) : " " * 16 }
  puts format("%-7s %-22s %8d %8d  %s", m, c, r["stock"], r.fetch("stock2", 0), cells.join("  "))
end
