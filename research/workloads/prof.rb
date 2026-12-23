# usage: ruby --yjit prof.rb NAME [variant.rb] [runs]
require ARGV[1] if ARGV[1] && ARGV[1] != "-"
require "/Users/irinanazarova/Projects/ruby-vs-python-bench/web/ruby/workloads"
require "stackprof"
name = ARGV[0]; runs = Integer(ARGV[2] || 10)
b = Workloads.const_get(name).new
5.times { b.run }
gc0 = GC.stat
prof = StackProf.run(mode: :cpu, interval: 200, raw: false) { runs.times { b.run } }
gc1 = GC.stat
StackProf::Report.new(prof).print_text(false, 18)
puts "GC time ms/run: #{((gc1[:time]-gc0[:time]).to_f/runs).round(2)}  gc count/run #{((gc1[:count]-gc0[:count]).to_f/runs).round(2)} allocs/run #{(gc1[:total_allocated_objects]-gc0[:total_allocated_objects])/runs}"
