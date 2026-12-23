# frozen_string_literal: true
# replaces: ReportAggregate
#
# Same steps as workloads.rb, written the way the Python version is: the month
# groups are filled by one each loop into a Hash of arrays (Python: a
# defaultdict(list) loop), not Enumerable#group_by, and the refund count is an
# each loop. Under YJIT and ZJIT, Array#each, #map and #select are Ruby code the
# JIT compiles together with the block; group_by and count are C functions that
# call back into the block once per element. The two sums per month stay
# Array#sum, as Python keeps its two sum() passes.
require_relative "../workloads"

module Workloads
  remove_const(:ReportAggregate) if const_defined?(:ReportAggregate, false)

  class ReportAggregate
    def initialize
      rng = Rng.new(6)
      @orders = Array.new(3000) do |i|
        { id: i, customer_id: rng.int(200), status: rng.pick(STATUSES),
          total_cents: 500 + rng.int(100000), month: 1 + rng.int(12), items: 1 + rng.int(6) }
      end
    end

    def run
      paid = @orders.select { |o| o[:status] == "paid" }
      by_customer = Hash.new(0)
      paid.each { |o| by_customer[o[:customer_id]] += o[:total_cents] }
      top = by_customer.sort_by { |id, total| [-total, id] }.first(20)
      groups = Hash.new { |h, month| h[month] = [] }
      paid.each { |o| groups[o[:month]] << o }
      monthly = groups.transform_values do |os|
        sum = os.sum { |o| o[:total_cents] }
        { count: os.size, sum: sum, avg: sum / os.size, items: os.sum { |o| o[:items] } }
      end
      refunds = 0
      @orders.each { |o| refunds += 1 if o[:status] == "refunded" }
      acc = refunds * 10000 / @orders.size
      top.each { |id, total| acc = Workloads.mix(acc, id + total) }
      monthly.keys.sort.each do |m|
        r = monthly[m]
        acc = Workloads.mix(acc, r[:count] + r[:sum] + r[:avg] + r[:items])
      end
      acc
    end
  end
end
