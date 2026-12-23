require "/Users/irinanazarova/Projects/ruby-vs-python-bench/web/ruby/workloads"
orders = Workloads::ReportAggregate.new.instance_variable_get(:@orders)
paid = orders.select { |o| o[:status] == "paid" }
bc = Hash.new(0); paid.each { |o| bc[o[:customer_id]] += o[:total_cents] }
def t(l, n = 400) = (yield; t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC); n.times { yield }; printf("%-22s %7.1f us\n", l, (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1e6 / n))
3.times do
t("select") { orders.select { |o| o[:status] == "paid" } }
t("by_customer") { h = Hash.new(0); paid.each { |o| h[o[:customer_id]] += o[:total_cents] } }
t("sort_by arr") { bc.sort_by { |id, total| [-total, id] }.first(20) }
t("group loop") { g = Hash.new { |h, k| h[k] = [] }; paid.each { |o| g[o[:month]] << o } }
t("group_by") { paid.group_by { |o| o[:month] } }
t("sums") { paid.sum { |o| o[:total_cents] }; paid.sum { |o| o[:items] } }
t("count") { orders.count { |o| o[:status] == "refunded" } }
t("count loop") { r = 0; orders.each { |o| r += 1 if o[:status] == "refunded" } }
puts
end
