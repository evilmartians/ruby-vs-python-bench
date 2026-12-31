# Pitchfork (Shopify): single-threaded workers forked from a "mold" that is re-created from a warmed worker.
worker_processes Integer(ENV.fetch("WEB_CONCURRENCY", 8))
listen "[::]:3000"
timeout 30
refork_after [50, 100, 1000] unless ENV["PITCHFORK_REFORK"] == "0"

after_mold_fork do |_server, _mold|
  Process.warmup unless ENV["PITCHFORK_NO_WARMUP"]   # research/frameworks/fly/fw.sh -nowarmup
end

# HEAPPROBE=1 (research/frameworks/fly/heapprobe.sh): log GC counters every 100 requests per worker. Workers 0 and 1
# of generation HEAPPROBE_GEN and later also save their pagemap and a heap dump after each request count in
# HEAPPROBE_AT, so fly/pagemap.rb can tell Ruby heap pages from malloc pages, and shared pages from private ones.
if ENV["HEAPPROBE"]
  require "objspace"
  require "json"
  probe_dir = "/tmp/probe"
  at = ENV.fetch("HEAPPROBE_AT", "").split(",").map(&:to_i)
  min_gen = Integer(ENV.fetch("HEAPPROBE_GEN", 0))
  reqs = 0
  log = lambda do |tag|
    g = GC.stat
    File.open("#{probe_dir}/ts-#{Process.pid}.log", "a") do |f|
      f.puts [tag, reqs, g[:minor_gc_count], g[:major_gc_count], g[:heap_allocated_pages], g[:heap_live_slots],
        g[:heap_free_slots], g[:old_objects], g[:total_allocated_objects], g[:malloc_increase_bytes], g[:compact_count]].join(" ")
    end
  end
  snap = lambda do |name|
    pages = {}
    regions = File.readlines("/proc/self/maps").filter_map do |l|
      a, perm, _o, _d, inode, n = l.split(" ", 6)
      a.split("-").map { _1.to_i(16) } if perm.start_with?("rw") && inode == "0" && ["", "[heap]"].include?(n.to_s.strip)
    end
    File.open("/proc/self/pagemap", "rb") do |f|
      regions.each do |s, e|
        f.seek(s / 4096 * 8)
        # 32-bit halves: 64-bit entries with bit 63 set would each allocate a Bignum on the heap being measured
        w = f.read((e - s) / 4096 * 8).unpack("L<*")
        (w.size / 2).times { |i| hi = w[2 * i + 1]; pages[s + i * 4096] = hi[24] if hi[31] == 1 }
      end
    end
    File.binwrite("#{probe_dir}/#{name}.snap", Marshal.dump(pages))
    File.write("#{probe_dir}/#{name}.gc.json", JSON.generate(reqs: reqs, gc: GC.stat, heap: GC.stat_heap))
    File.open("#{probe_dir}/#{name}.heap.json", "w") { |f| ObjectSpace.dump_all(output: f) }
  end
  # HEAPPROBE=dump: no logging and no snapshots; a worker only dumps its heap when /tmp/probe/dump-<pid> appears,
  # so the probe can read the pagemap from outside first and use the dump only to label Ruby heap pages.
  quiet = ENV["HEAPPROBE"] == "dump"
  after_mold_fork { |_s, _m| log.call("mold-after-warmup") } unless quiet   # runs after the Process.warmup hook above
  after_worker_fork { |_s, _w| reqs = 0; log.call("fork") unless quiet }
  after_request_complete do |_s, w, _env|
    reqs += 1
    if quiet
      trigger = "#{probe_dir}/dump-#{Process.pid}"
      if File.exist?(trigger)
        File.delete(trigger)
        File.open("#{probe_dir}/#{Process.pid}.heap.tmp", "w") { |f| ObjectSpace.dump_all(output: f) }
        File.rename("#{probe_dir}/#{Process.pid}.heap.tmp", "#{probe_dir}/#{Process.pid}.heap.json")
      end
      next
    end
    log.call("req") if reqs % 100 == 0
    if at.include?(reqs) && w.nr < 2 && w.generation >= min_gen
      log.call("snap")
      snap.call("g#{w.generation}-w#{w.nr}-r#{reqs}-#{Process.pid}")
    end
  end
end
