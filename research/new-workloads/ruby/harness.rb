# frozen_string_literal: true
# Usage: ruby harness.rb NAME [iterations] [inner]
# Same output format as web/ruby/harness.rb, for the draft workloads in new_workloads.rb.
require_relative "new_workloads"

name = ARGV.fetch(0)
iterations = Integer(ARGV[1] || 10)
inner = Integer(ARGV[2] || 1)
bench = Workloads.const_get(name).new
result = nil
iterations.times do
  t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
  inner.times { result = bench.run }
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) - t0
  puts "#{name}: iterations=1 runtime: #{elapsed / 1000}us"
end
puts "#{name}: checksum=#{result}"
