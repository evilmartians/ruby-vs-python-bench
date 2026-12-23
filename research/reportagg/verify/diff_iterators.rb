# Differential check, not a benchmark. Prints the result (value, class, or exception) of
# Array#sum/#count/#each_with_index/#group_by/#<=> over many generated inputs, so the
# output of a stock build (C implementations) can be diffed against the patched build
# under --zjit and --yjit (Ruby implementations). Usage: ruby [--zjit] diff_iterators.rb
srand(20261222)
VALUES = [0, 1, -1, 7, 2**61, 2**62 - 1, -(2**62), 2**62, 2**64, -(2**70), 0.1, -0.0, 1e100, -1e100,
          1.0, 2.5, Float::INFINITY, -Float::INFINITY, Float::NAN, 1/3r, -2/7r, 3r, 1i, Complex(0.5, 2),
          "a", "b", "", nil, :sym, [1], [1, "a"]].freeze
NUMERIC = VALUES.grep(Numeric).freeze
INTS = VALUES.grep(Integer).freeze

def show(x)
  case x
  when Float then x.nan? ? "NaN" : "#{x.inspect}:F"
  when Hash then "{" + x.map { |k, v| "#{show(k)}=>#{show(v)}" }.join(",") + "}"
  when Array then "[" + x.map { |v| show(v) }.join(",") + "]"
  else "#{x.inspect}:#{x.class}"
  end
end

def try
  show(yield)
rescue => e
  "#{e.class}: #{e.message}"
end

out = []
3000.times do |n|
  pool = [INTS, NUMERIC, VALUES][n % 3]
  ary = Array.new(rand(0..12)) { pool.sample }
  init = [[], [0], [5], [2**64], [0.0], [1.5], [1/2r], [""], [[]]].sample
  out << "#{n} #{show(ary)} init=#{show(init)}"
  out << " sum!     " + try { ary.sum(*init) }
  out << " sum{x}   " + try { ary.sum(*init) { |x| x } }
  out << " sum{2x}  " + try { ary.sum(*init) { |x| x.is_a?(Numeric) ? x * 2 : x } }
  out << " sum{f}   " + try { ary.sum(*init) { |x| x.is_a?(Integer) ? x * 0.1 : x } }
  out << " count{}  " + try { ary.count { |x| x.is_a?(Numeric) && x.real? && x.to_f > 0 } }
  out << " count(1) " + try { ary.count(1) }
  out << " count    " + try { ary.count }
  out << " ewi      " + try { r = []; ary.each_with_index { |x, i| r << [i, x] }; r }
  out << " ewi brk  " + try { ary.each_with_index { |x, i| break i if x == 1 } }
  out << " group_by " + try { ary.group_by { |x| x.class } }
  other = ary.dup
  other[rand(other.size + 1)] = pool.sample if rand < 0.5
  out << " <=>      " + try { ary <=> other }
  out << " sort_by  " + try { ary.each_with_index.map { |x, i| [i % 3, i] }.sort_by { |k, i| [-k, i] } }
end
# Deterministic inputs that hit each hand-over point in the Ruby Array#sum.
[[0.1] * 10, [1e100, 1.0, -1e100], [2**62 - 1, 1, 0.5], [2**62 - 1, 2**62 - 1, -(2**62), 1/2r],
 [1, 2, 3, 2**64, 0.25], [3, 5r, 7.0, 1i]].each do |ary|
  out << "fixed #{show(ary)} #{try { ary.sum { |x| x } }} #{try { ary.sum(0) { |x| x } }} #{try { ary.sum(0.0) { |x| x } }}"
end
puts out
