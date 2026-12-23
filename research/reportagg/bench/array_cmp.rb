# Microbenchmark for "Skip the recursion guard in Array#<=> for Integer and String
# elements". Not run. The same cases are in benchmark/array_cmp.yml for benchmark-driver.
require "benchmark"
ints1, ints2 = [5, 7], [5, 8]
strs1, strs2 = %w[alpha beta], %w[alpha gamma]
by_customer = Array.new(200) { |i| [i, (i * 7919) % 100_000] }.to_h
Benchmark.bm(22) do |x|
  x.report("int pair <=>")    { 1_000_000.times { ints1 <=> ints2 } }
  x.report("str pair <=>")    { 1_000_000.times { strs1 <=> strs2 } }
  x.report("sort_by [-v, k]") { 5_000.times { by_customer.sort_by { |id, total| [-total, id] } } }
end
