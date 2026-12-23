# Division of two bignums of about the same size, so the quotient is one digit.
# Run it on a Ruby built with GMP and on one built --without-gmp.
#
#   ruby repro.rb
#
# With GMP each division converts both operands to mpz_t and the results back,
# which costs about three times the division itself.

puts RUBY_DESCRIPTION
puts defined?(Integer::GMP_VERSION) ? Integer::GMP_VERSION : "no GMP"

def bench(label, n)
  t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  n.times { yield }
  us = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t) * 1e6 / n
  printf "%-36s %9.2f us\n", label, us
end

[1_000, 5_000, 20_000].each do |digits|
  x = 7**(digits * Math.log(10, 7)).ceil % 10**digits + 10**(digits - 1)
  y = x / 3 + 12345                     # same length, quotient is 2 or 3
  z = 3**(digits / 2 * Math.log(10, 3)).ceil
  bench("#{digits} digits / #{digits} digits", 200_000_000 / digits / 10) { x / y }
  bench("#{digits} digits / #{digits / 2} digits", 20_000_000 / digits / 10) { x / z }
end
