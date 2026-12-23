# Usage: ruby divcost.rb XDIGITS YDIGITS ITERATIONS [op]
# Divides an XDIGITS-decimal-digit Integer by a YDIGITS-digit one ITERATIONS times.
# op is "/" (default), "divmod" or "%". Run once with ITERATIONS=0 and subtract to
# get the cost of the divisions alone (see icount.sh).
xd, yd, n = ARGV[0, 3].map { Integer(_1) }
op = (ARGV[3] || "/").to_sym
x = 7**(xd * Math.log(10, 7)).ceil % 10**xd + 10**(xd - 1)
y = 3**(yd * Math.log(10, 3)).ceil % 10**yd + 10**(yd - 1)
i = 0
while i < n
  x.send(op, y)
  i += 1
end
