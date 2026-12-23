# Medians from a hmac_concurrency_run.rb log, optionally without some rounds:
#   ruby conc_tables.rb out/review-LIB-conc.md.log [DROP_ROUND...]
log, *drop = ARGV
drop = drop.map(&:to_i)
txt = File.read(log)
txt = txt[txt.rindex("== ")..]
vals = Hash.new { |h, k| h[k] = [] }
txt.scan(/^round (\d+) (\w+) (\d+) (\S+): sigs_per_s=(\d+)/) do |r, mode, w, name, v|
  vals[[mode, w.to_i, name]] << v.to_f unless drop.include?(r.to_i)
end
med = ->(a) { s = a.sort; s.size.odd? ? s[s.size / 2] : (s[s.size / 2 - 1] + s[s.size / 2]) / 2.0 }
k = ->(v) { format("%.0fk", v / 1e3) }
n = vals.values.first.size
puts "medians of #{n} rounds#{drop.empty? ? '' : " (round #{drop.join(', ')} dropped)"}"
puts "| mode | workers | master sigs/s | patched sigs/s | patched/master | master per worker vs 1 | patched per worker vs 1 |"
puts "|---|---:|---:|---:|---:|---:|---:|"
%w[ractors processes].each do |mode|
  [1, 4, 8].each do |w|
    m, p = %w[master patched].map { med.(vals[[mode, w, _1]]) }
    m1, p1 = %w[master patched].map { med.(vals[[mode, 1, _1]]) }
    puts "| #{mode} | #{w} | #{k.(m)} | #{k.(p)} | #{format('%.2fx', p / m)} | #{format('%.0f%%', 100 * m / w / m1)} | #{format('%.0f%%', 100 * p / w / p1)} |"
  end
end
