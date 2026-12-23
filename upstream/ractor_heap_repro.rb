# Usage: ruby ractor_heap_repro.rb thread|ractor [passes] [--why]
# --why also tallies what triggered each GC (checked after every row, so don't time it).
require "erb"
Warning[:experimental] = false

def rows = Array.new(200) { |i| ["Product #{i}", "A fairly long product description, number #{i}, " * 3] }

def row_html(name, desc) = "<tr><td>#{ERB::Util.html_escape(name)}</td><td>#{ERB::Util.html_escape(desc.dup)}</td></tr>"

def render(rows, why = nil)
  buf = +"<table>"
  rows.each do |name, desc|
    buf << row_html(name, desc)
    next unless why
    count = GC.count
    next if count == why[:last]
    info = GC.latest_gc_info
    key = info[:major_by] ? "major_by=#{info[:major_by]}" : "minor gc_by=#{info[:gc_by]}"
    why[:tally][key] += 1
    why[:last] = count
  end
  buf << "</table>"
  buf.bytesize
end

def job(passes, why)
  data = rows
  w = why ? { last: GC.count, tally: Hash.new(0) } : nil
  s0 = GC.stat
  t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  passes.times { render(data, w) }
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0
  s1 = GC.stat
  minors = s1[:minor_gc_count] - s0[:minor_gc_count]
  allocated = s1[:total_allocated_objects] - s0[:total_allocated_objects]
  stats = { seconds: elapsed.round(2), minor_gc: minors, major_gc: s1[:major_gc_count] - s0[:major_gc_count],
            allocations_per_gc: allocated / [s1[:count] - s0[:count], 1].max, heap_pages: s1[:heap_allocated_pages],
            old_objects: s1[:old_objects], oldmalloc_limit_mb: s1[:oldmalloc_increase_bytes_limit] >> 20 }
  stats[:gc_triggers] = w[:tally].sort_by { -_2 }.to_h if w
  stats
end

mode, passes, why = ARGV[0], Integer(ARGV[1] || 20_000), ARGV.include?("--why")
stats = mode == "ractor" ? Ractor.new(passes, why) { |n, y| job(n, y) }.value : Thread.new { job(passes, why) }.value
rss_mb = `ps -o rss= -p #{Process.pid}`.to_i / 1024
puts "#{RUBY_DESCRIPTION}\n#{mode}: #{stats} rss=#{rss_mb}MB"
