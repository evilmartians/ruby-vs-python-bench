require "/Users/irinanazarova/Projects/ruby-vs-python-bench/web/ruby/workloads"
orders = Workloads::ReportAggregate.new.instance_variable_get(:@orders)
bc = Hash.new(0); orders.select { |o| o[:status] == "paid" }.each { |o| bc[o[:customer_id]] += o[:total_cents] }
ref = bc.sort_by { |id, total| [-total, id] }.first(20)
def t(l, n = 400) = (r = yield; t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC); n.times { yield }; printf("%-34s %7.1f us\n", l, (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1e6 / n); r)
keys = bc.map { |id, total| [-total, id] }
2.times do
a = t("sort_by [-t, id]") { bc.sort_by { |id, total| [-total, id] }.first(20) }
b = t("min_by(20) [-t, id]") { bc.min_by(20) { |id, total| [-total, id] } }
c = t("to_a.sort! block") { bc.to_a.sort! { |(ia, ta), (ib, tb)| (tb <=> ta).nonzero? || ia <=> ib }.first(20) }
d = t("sort_by int key (no ties case)") { bc.sort_by { |id, total| -total }.first(20) }
t("pre-made keys: keys.sort") { keys.sort }
t("each pairs only") { bc.each { |id, total| } }
t("map to keys") { bc.map { |id, total| [-total, id] } }
raise "a!=b" unless a == ref && b == ref && c == ref
end
