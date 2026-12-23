# frozen_string_literal: true
# Usage: ruby [--zjit|--yjit] research/jit/loop.rb NAME SECONDS
# Runs the workload NAME in a loop for SECONDS, for an external sampler (macOS `sample`).
require_relative "../../web/ruby/workloads"
name = ARGV.fetch(0)
secs = Float(ARGV[1] || 8)
bench = Workloads.const_get(name).new
5.times { bench.run }
$stdout.puts "ready #{Process.pid}"; $stdout.flush
t_end = Process.clock_gettime(Process::CLOCK_MONOTONIC) + secs
r = nil
r = bench.run while Process.clock_gettime(Process::CLOCK_MONOTONIC) < t_end
puts "#{name}: checksum=#{r}"
