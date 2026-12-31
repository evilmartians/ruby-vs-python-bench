# Split a worker's anonymous memory into Ruby heap pages and everything else (malloc, YJIT data), and each into
# pages still shared with the mold and pages the worker owns alone (written or allocated since fork).
# Usage: ruby pagemap.rb <pid> <snapshot.bin> [heap dump]. "snap" mode saves the pagemap; with a dump it reports.
PAGE = 4096
mode, pid, snap, dump = ARGV
if mode == "snap"
  regions = File.readlines("/proc/#{pid}/maps").filter_map do |l|
    a, perm, _o, _d, inode, name = l.split(" ", 6)
    next unless perm.start_with?("rw") && inode == "0" && ["", "[heap]"].include?(name.to_s.strip)
    a.split("-").map { _1.to_i(16) }
  end
  pages = {}
  File.open("/proc/#{pid}/pagemap", "rb") do |f|
    regions.each do |s, e|
      f.seek(s / PAGE * 8)
      f.read((e - s) / PAGE * 8).unpack("Q<*").each_with_index { |v, i| pages[s + i * PAGE] = v[56] if v[63] == 1 }
    end
  end
  File.binwrite(snap, Marshal.dump(pages))
  exit
end
pages = Marshal.load(File.binread(snap))          # 4 KB page => 1 if only this process maps it
types = Hash.new { |h, k| h[k] = Hash.new(0) }    # 4 KB page => object type => count
young = Hash.new(0)
File.foreach(dump) do |l|
  a = l[/"address":"0x(\h+)"/, 1] or next
  t = l[/"type":"(\w+)"/, 1]
  t = "IMEMO/#{l[/"imemo_type":"(\w+)"/, 1]}" if t == "IMEMO"
  pg = a.to_i(16) & ~(PAGE - 1)
  types[pg][t] += 1
  young[pg] += 1 unless l.include?('"old":true')
end
heap = {}
types.each_key { |pg| base = pg & ~0xFFFF; 16.times { heap[base + _1 * PAGE] = true } }   # 64 KB Ruby heap pages
mb = ->(n) { (n * PAGE / 1048576.0).round(1) }
sum = Hash.new(0)
pages.each { |pg, excl| sum[[heap[pg] ? :heap : :other, excl == 1 ? :private : :shared]] += 1 }
puts "pid #{pid}: ruby-heap private=#{mb[sum[[:heap, :private]]]} shared=#{mb[sum[[:heap, :shared]]]} MB | " \
     "other-anon private=#{mb[sum[[:other, :private]]]} shared=#{mb[sum[[:other, :shared]]]} MB"
%i[private shared].each do |kind|
  tally = Hash.new(0); yc = 0; n = 0
  pages.each { |pg, excl| next unless heap[pg] && (excl == 1) == (kind == :private); n += 1; yc += young[pg]; types[pg].each { |t, c| tally[t] += c } }
  tot = tally.values.sum
  puts "  #{kind} heap pages: #{n}, objects #{tot}, young (not old) #{yc} | " +
       tally.sort_by { -_2 }.first(10).map { |t, c| "#{t} #{(100.0 * c / [tot, 1].max).round(1)}%" }.join(", ")
end
