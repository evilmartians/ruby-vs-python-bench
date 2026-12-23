# -r this before web/ruby/harness.rb's workload: prints objects allocated and
# GC runs per SessionSign#run, after one warm-up run.
require_relative "../../web/ruby/workloads"
b = Workloads::SessionSign.new
b.run
GC.start
s0 = GC.stat
r = 10.times { b.run }
s1 = GC.stat
printf "objects/run %d  minor_gc/run %.2f  major_gc/run %.2f  malloc_bytes(oldmalloc+malloc incr ignored)\n",
  (s1[:total_allocated_objects] - s0[:total_allocated_objects]) / 10,
  (s1[:minor_gc_count] - s0[:minor_gc_count]) / 10.0, (s1[:major_gc_count] - s0[:major_gc_count]) / 10.0
