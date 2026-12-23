# Differential check for the Array#<=> fast path, not a benchmark. Prints Array#<=> for every
# pair of a value list heavy on Float edge cases (NaN, -0.0, infinities, subnormals, Float vs
# Integer/Bignum/Rational), with the pair first, after an equal flat prefix, after a Symbol
# (so it is compared inside the recursion guard), and before a deciding element; plus sort,
# sort_by, max and min on keys built from it. Diff the output of a stock build against the
# patched one. Usage: ruby [--zjit|--yjit] diff_array_cmp.rb
nan = Float::NAN
inf = Float::INFINITY
VALS = [0.0, -0.0, 1.0, -1.0, 1.5, 0.1, 1e308, -1e308, Float::MAX, Float::MIN, 5e-324, -5e-324,
        inf, -inf, nan, -nan, 2.0**62, 2.0**63, 0, 1, -1, 2**62 - 1, 2**62, 2**64, -(2**64),
        1/3r, 3r, 1i, "a", "b", "", :s, nil, [1.0], [nan]].freeze

def show(x)
  case x
  when Float then x.nan? ? "NaN" : "#{x.inspect}:F"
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
VALS.each_with_index do |x, i|
  VALS.each_with_index do |y, j|
    row = ["#{i},#{j}"]
    row << try { [x] <=> [y] }
    row << try { [7, "k", 2.5, x] <=> [7, "k", 2.5, y] }
    row << try { [:s, x] <=> [:s, y] }
    row << try { [x, 1] <=> [y, 2] }
    row << try { [x, 2.0] <=> [y, 1.0] }
    row << try { [x] <=> [y, 0] }
    row << try { (x <=> y) == ([x] <=> [y]) }
    out << row.join(" ")
  end
end
floats = VALS.grep(Float).reject(&:nan?)
keys = floats.each_with_index.map { |f, i| [f, -i] } + floats.each_with_index.map { |f, i| [f, i] }
out << "sort " + try { keys.sort }
out << "sort_by " + try { keys.sort_by { |f, i| [-f, i] } }
out << "max " + try { keys.max }
out << "min " + try { keys.min }
out << "sort nan " + try { [[1.0, 1], [nan, 2], [0.5, 3]].sort }
out << "sort_by nan " + try { [1.0, nan, 0.5].sort_by { |f| [f] } }
out << "zero tie " + try { [[0.0, 2], [-0.0, 1], [0.0, 0]].sort.map { |f, i| [f.to_s, i] } }
puts out
