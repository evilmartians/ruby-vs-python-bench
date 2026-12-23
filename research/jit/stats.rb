# frozen_string_literal: true
# Usage: ruby --yjit-stats|--zjit-stats-quiet research/jit/stats.rb NAME [warmup] [measured] [inner]
# Runs the web workload NAME, resets JIT stats after warm-up, then prints the
# steady-state stats only (to stderr). Correctness: prints the checksum.
require_relative "../../web/ruby/workloads"

name = ARGV.fetch(0)
warmup = Integer(ARGV[1] || 6)
measured = Integer(ARGV[2] || 6)
inner = Integer(ARGV[3] || 1)
bench = Workloads.const_get(name).new
result = nil
warmup.times { inner.times { result = bench.run } }
zjit = defined?(RubyVM::ZJIT) && RubyVM::ZJIT.enabled?
yjit = defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled?
RubyVM::ZJIT.reset_stats! if zjit && RubyVM::ZJIT.stats_enabled?
RubyVM::YJIT.reset_stats! if yjit && RubyVM::YJIT.stats_enabled?
gc0 = GC.stat
measured.times { inner.times { result = bench.run } }
gc1 = GC.stat
puts "#{name}: checksum=#{result}"
$stderr.puts "GC during measured: count=#{gc1[:count] - gc0[:count]} minor=#{gc1[:minor_gc_count] - gc0[:minor_gc_count]} major=#{gc1[:major_gc_count] - gc0[:major_gc_count]} time_ms=#{gc1[:time] - gc0[:time]} allocated=#{gc1[:total_allocated_objects] - gc0[:total_allocated_objects]}"
if zjit && RubyVM::ZJIT.stats_enabled?
  $stderr.puts RubyVM::ZJIT.stats_string
elsif yjit && RubyVM::YJIT.stats_enabled?
  $stderr.puts RubyVM::YJIT.stats_string
end
