# frozen_string_literal: true
# replaces: ReportAggregate
#
# report_aggregate_loops.rb with each order as a Data value object
# (Order = Data.define(...)) instead of a Hash with symbol keys: o.total_cents
# instead of o[:total_cents]. Rows that come out of a database usually reach
# Ruby code as objects with readers (ActiveRecord models, Struct, Data), and
# YJIT and ZJIT compile a Data reader to a direct field load.
#
# This changes the data representation, so it is fair only next to the Python
# counterpart that does the same: a slots dataclass
# (research/python_counterparts/report_aggregate_dataclass.py).
require_relative "../workloads"

module Workloads
  remove_const(:ReportAggregate) if const_defined?(:ReportAggregate, false)

  class ReportAggregate
    Order = Data.define(:id, :customer_id, :status, :total_cents, :month, :items)

    def initialize
      rng = Rng.new(6)
      @orders = Array.new(3000) do |i|
        Order.new(id: i, customer_id: rng.int(200), status: rng.pick(STATUSES),
                  total_cents: 500 + rng.int(100000), month: 1 + rng.int(12), items: 1 + rng.int(6))
      end
    end

    def run
      paid = @orders.select { |o| o.status == "paid" }
      by_customer = Hash.new(0)
      paid.each { |o| by_customer[o.customer_id] += o.total_cents }
      top = by_customer.sort_by { |id, total| [-total, id] }.first(20)
      groups = Hash.new { |h, month| h[month] = [] }
      paid.each { |o| groups[o.month] << o }
      monthly = groups.transform_values do |os|
        sum = os.sum(&:total_cents)
        { count: os.size, sum: sum, avg: sum / os.size, items: os.sum(&:items) }
      end
      refunds = 0
      @orders.each { |o| refunds += 1 if o.status == "refunded" }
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
