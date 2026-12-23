# Instruction-count microbenchmark for Array#sum and #count, block and blockless forms.
# Usage: ruby [--yjit|--zjit] array_sum_count_insns.rb CASE N
# Run with two N and take the difference in instructions retired over the difference in N.
# Each loop is a method, so the JITs compile it and the block it passes.
SMALL = [1, 2, 3]
FLOATS = [1.0, 2.5, 0.25]
BIG = Array.new(1000) { |i| i }
CASES = {
  "sum_small"         => ->(n) { a = SMALL; i = 0; while i < n; a.sum; i += 1; end },
  "sum_small_init"    => ->(n) { a = SMALL; i = 0; while i < n; a.sum(0); i += 1; end },
  "sum_float_small"   => ->(n) { a = FLOATS; i = 0; while i < n; a.sum; i += 1; end },
  "sum_big"           => ->(n) { a = BIG; i = 0; while i < n; a.sum; i += 1; end },
  "count_small"       => ->(n) { a = SMALL; i = 0; while i < n; a.count; i += 1; end },
  "count_obj_small"   => ->(n) { a = SMALL; i = 0; while i < n; a.count(2); i += 1; end },
  "sum_block_small"   => ->(n) { a = SMALL; i = 0; while i < n; a.sum { |x| x }; i += 1; end },
  "sum_block_big"     => ->(n) { a = BIG; i = 0; while i < n; a.sum { |x| x }; i += 1; end },
  "count_block_small" => ->(n) { a = SMALL; i = 0; while i < n; a.count { |x| x > 1 }; i += 1; end },
  "count_block_big"   => ->(n) { a = BIG; i = 0; while i < n; a.count { |x| x > 1 }; i += 1; end },
}
def run(body, n)
  # Warm up in small chunks so the JITs compile the lambda body and its block.
  100.times { body.call(1) }
  body.call(n)
end
run(CASES.fetch(ARGV[0]), Integer(ARGV[1]))
