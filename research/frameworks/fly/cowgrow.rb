# cowgrow.rb: a prefork worker in miniature. The parent builds a long-lived heap with gaps (as an app's boot does),
# calls Process.warmup and forks; the child then serves "requests" that each allocate and drop a few thousand
# objects, and reports its private dirty memory as it goes. Usage: ruby cowgrow.rb [requests]
def private_dirty_mb = File.read("/proc/self/smaps_rollup")[/^Private_Dirty:\s+(\d+)/, 1].to_i / 1024.0
srand(1)
keep = []
800_000.times do |i|
  o = case i % 4
      when 0 then "s" * (10 + i % 60)
      when 1 then Array.new(i % 9)
      when 2 then { a: i, b: i.to_s }
      else Object.new
      end
  keep << o if rand < 0.5
end
Process.warmup
s = GC.stat
puts "#{RUBY_VERSION}: pages=#{s[:heap_allocated_pages]} live=#{s[:heap_live_slots]} free=#{s[:heap_free_slots]}"
rd, wr = IO.pipe
pid = fork do
  rd.close
  live = []
  out = []
  (1..Integer(ARGV[0] || 600)).each do |req|
    3000.times { |i| live << ["x" * (30 + i % 50), { k: i }, Array.new(5, i)] }
    live.clear
    out << format("%d:%.0f", req, private_dirty_mb) if [1, 10, 30, 100, 300, 600, 1000].include?(req)
  end
  s2 = GC.stat
  wr.puts "child private dirty MB by request #{out.join(" ")} | minor GCs #{s2[:minor_gc_count] - s[:minor_gc_count]}, major #{s2[:major_gc_count] - s[:major_gc_count]}"
end
wr.close
Process.wait(pid)
puts rd.read
