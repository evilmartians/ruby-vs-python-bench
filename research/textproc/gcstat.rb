# Usage: ruby [--yjit] gcstat.rb [variant.rb]  -> GC counts and allocations per TextProcessing run
require ARGV[0] ? File.expand_path(ARGV[0]) : File.expand_path("../../web/ruby/workloads", __dir__)
b = Workloads::TextProcessing.new
5.times { b.run }
s0 = GC.stat; o0 = GC.stat(:total_allocated_objects); m0 = GC.stat(:malloc_increase_bytes)
n = 30
r = nil; n.times { r = b.run }
s1 = GC.stat
%i[minor_gc_count major_gc_count total_allocated_objects time marking_time sweeping_time].each do |k|
  printf "%-24s %10.1f per run\n", k, (s1[k] - s0[k]).to_f / n
end
p r
p GC.latest_gc_info.slice(:major_by, :gc_by)
