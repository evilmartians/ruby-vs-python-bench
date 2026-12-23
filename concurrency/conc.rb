# frozen_string_literal: true
# Usage: ruby conc.rb MODE NAME WORKERS PER_WORKER
# MODE: threads | ractors | processes. Each worker builds its own workload and
# runs it PER_WORKER times. Prints wall-clock seconds and runs per second.
require_relative "../web/ruby/workloads"

mode, name = ARGV[0], ARGV[1]
workers, per = Integer(ARGV[2]), Integer(ARGV[3])
Warning[:experimental] = false

def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)

# MEMREPORT=1 (macOS): each process prints its lifetime peak footprint
# (rusage_info_v4.ri_lifetime_max_phys_footprint) as it finishes; bench/mem_run.py sums them.
MEMREPORT = ENV["MEMREPORT"] == "1"
if MEMREPORT
  require "fiddle"
  RUSAGE = Fiddle::Function.new(Fiddle.dlopen(nil)["proc_pid_rusage"],
                                [Fiddle::TYPE_INT, Fiddle::TYPE_INT, Fiddle::TYPE_VOIDP], Fiddle::TYPE_INT)
end
def report_mem
  return unless MEMREPORT
  buf = "\0".b * 1024
  RUSAGE.call(Process.pid, 4, buf)
  $stdout.puts "mem_peak pid=#{Process.pid} bytes=#{buf.unpack("@16Q29")[28]}"
  $stdout.flush
end

t0 = clock
case mode
when "threads"
  Array.new(workers) do
    Thread.new { b = Workloads.const_get(name).new; per.times { b.run } }
  end.each(&:join)
when "ractors"
  Array.new(workers) do
    Ractor.new(name, per) do |n, k|
      b = Workloads.const_get(n).new
      k.times { b.run }
      :done
    end
  end.each(&:value)
when "processes"
  Array.new(workers) do
    fork { b = Workloads.const_get(name).new; per.times { b.run }; report_mem }
  end.each { |pid| Process.wait(pid); raise "worker failed" unless $?.success? }
else
  abort "unknown mode #{mode}"
end
wall = clock - t0
report_mem
puts format("%s %s workers=%d wall=%.4f rps=%.2f", mode, name, workers, wall, workers * per / wall)
