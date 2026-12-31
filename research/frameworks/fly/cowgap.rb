# cowgap.rb: does one minor GC in a forked child copy the parent's heap pages?
# Builds a heap with gaps (every other object dropped), optionally calls Process.warmup, forks, and reports the
# child's private dirty memory before and after a single GC.start(full_mark: false).
def private_dirty_mb = File.read("/proc/self/smaps_rollup")[/^Private_Dirty:\s+(\d+)/, 1].to_i / 1024.0
keep = []
600_000.times { |i| o = Object.new; keep << o if i % 2 == 0 }
# OLD=1: four full GCs promote every survivor to the old generation and keep the gaps (Process.warmup also
# compacts, which fills most gaps in this toy heap; a Rails heap keeps many, around pinned objects).
(ENV["OLD"] ? 4 : 1).times { GC.start }
Process.warmup if ENV["WARMUP"]
s = GC.stat
puts "#{RUBY_VERSION} warmup=#{!!ENV["WARMUP"]} old=#{!!ENV["OLD"]} old_objects=#{GC.stat(:old_objects)} heap pages=#{s[:heap_allocated_pages]} live=#{s[:heap_live_slots]} free=#{s[:heap_free_slots]}"
rd, wr = IO.pipe
pid = fork do
  rd.close
  before = private_dirty_mb
  GC.start(full_mark: false, immediate_sweep: true)
  after = private_dirty_mb
  wr.puts format("child private dirty: %.1f MB after fork, %.1f MB after one minor GC (+%.1f)", before, after, after - before)
end
wr.close
Process.wait(pid)
puts rd.read
