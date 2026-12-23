orders = Array.new(3000) { |i| { id: i, total: 500 + (i * 7919) % 100000, paid: i.odd? } }
ints = Array.new(3000) { |i| i }
def t(n) = (s = Process.clock_gettime(Process::CLOCK_MONOTONIC); n.times { yield }; ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - s) * 1e6 / n).round(1))
puts "hash block #{t(2000) { orders.count { |o| o[:paid] } }} us  int block #{t(2000) { ints.count { |x| x > 1500 } }} us  empty block #{t(2000) { ints.count { } }} us"
