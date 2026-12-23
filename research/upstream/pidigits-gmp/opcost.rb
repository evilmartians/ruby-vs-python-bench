# Usage: ruby opcost.rb OP DIGITS ITERATIONS   (OP: mul, sq, to_s, mulsmall)
# Same subtraction trick as divcost.rb: run with ITERATIONS=0 for the baseline.
op, d, n = ARGV[0], Integer(ARGV[1]), Integer(ARGV[2])
x = 7**(d * Math.log(10, 7)).ceil % 10**d + 10**(d - 1)
y = 3**(d * Math.log(10, 3)).ceil % 10**d + 10**(d - 1)
i = 0
case op
when "mul" then while i < n; x * y; i += 1; end
when "to_s" then while i < n; x.to_s; i += 1; end
when "pow" then m = y | 1; e = x >> (d * 3); while i < n; x.pow(65537, m); i += 1; end
end
