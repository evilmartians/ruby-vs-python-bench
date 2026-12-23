# Instruction-count microbenchmark for Array#count and #sum: blockless forms on Integer and
# Float arrays of 0, 1, 10 and 1000 elements, count(obj), and the block and init forms.
# Usage: ruby [--yjit|--zjit] array_sum_count_insns2.rb CASE N
# Run with two N and take the difference in instructions retired over the difference in N.
# Each loop is a lambda body called 100 times first, so the JITs compile it and its block.
ARYS = {}
[0, 1, 10, 1000].each do |n|
  ARYS["i#{n}"] = Array.new(n) { |i| i }
  ARYS["f#{n}"] = Array.new(n) { |i| i * 0.5 }
end
CASES = {}
ARYS.each do |k, a|
  CASES["sum_#{k}"]   = ->(n) { i = 0; while i < n; a.sum; i += 1; end }
  CASES["count_#{k}"] = ->(n) { i = 0; while i < n; a.count; i += 1; end }
end
%w[i1 i10 i1000].each do |k|
  a = ARYS[k]
  CASES["sum_init_#{k}"]    = ->(n) { i = 0; while i < n; a.sum(0); i += 1; end }
  CASES["sum_finit_#{k}"]   = ->(n) { i = 0; while i < n; a.sum(0.0); i += 1; end }
  CASES["count_obj_#{k}"]   = ->(n) { i = 0; while i < n; a.count(2); i += 1; end }
  CASES["count_block_#{k}"] = ->(n) { i = 0; while i < n; a.count { |x| x > 1 }; i += 1; end }
  CASES["sum_block_#{k}"]   = ->(n) { i = 0; while i < n; a.sum { |x| x }; i += 1; end }
  CASES["sum_block_init_#{k}"] = ->(n) { i = 0; while i < n; a.sum(10) { |x| x }; i += 1; end }
end
%w[f10 f1000].each do |k|
  a = ARYS[k]
  CASES["sum_block_#{k}"] = ->(n) { i = 0; while i < n; a.sum { |x| x }; i += 1; end }
end
# hexapdf's shape (TextFragment#width): a block that returns a Float for every element.
[3, 10, 30].each do |n|
  a = Array.new(n) { |i| i + 1 }
  CASES["sum_fblock_#{n}"] = ->(n) { i = 0; while i < n; a.sum { |x| x * 0.5 }; i += 1; end }
end
if ARGV.empty?
  puts CASES.keys
  exit
end
def run(body, n)
  100.times { body.call(1) }
  body.call(n)
end
run(CASES.fetch(ARGV[0]), Integer(ARGV[1]))
