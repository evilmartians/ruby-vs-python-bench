# Microbenchmark for "Define Array#count, #sum, #each_with_index and #group_by in Ruby
# for the JITs". Not run. Compare stock master and the patched build under --zjit and
# --yjit (the Ruby definitions only exist when a JIT is enabled).
require "benchmark"
orders = Array.new(3000) { |i| { id: i, month: i % 12, total: 500 + (i * 7919) % 100_000, paid: i.odd? } }
Benchmark.bm(22) do |x|
  x.report("count { }")           { 2_000.times { orders.count { |o| o[:paid] } } }
  x.report("sum { } Integer")     { 2_000.times { orders.sum { |o| o[:total] } } }
  x.report("sum { } Float")       { 2_000.times { orders.sum { |o| o[:total] * 0.01 } } }
  x.report("each_with_index")     { 2_000.times { orders.each_with_index { |o, i| break if i < 0 } } }
  x.report("each_with_index brk") { 200_000.times { orders.each_with_index { |o, i| break if i == 10 } } }
  x.report("group_by { }")        { 2_000.times { orders.group_by { |o| o[:month] } } }
end
