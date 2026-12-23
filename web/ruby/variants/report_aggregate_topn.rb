# frozen_string_literal: true
# replaces: ReportAggregate
#
# report_aggregate_loops.rb, with the top 20 customers taken by
# by_customer.min_by(20) { |id, total| [-total, id] } instead of sorting all
# 200 and keeping the first 20. min_by(n) returns the n smallest in order, the
# same 20 in the same order (the keys are unique, since each holds the id).
# BORDERLINE: this is a partial selection, not a full sort. Python's
# counterpart is heapq.nsmallest(20, ...) with the same key
# (research/python_counterparts/report_aggregate_nsmallest.py); report the two
# together. The reason it matters: sorting by an array key is slow on Ruby
# master, because every Array#<=> goes through the recursion guard and calls
# Integer#<=> per element (research/workloads.md, "Array#<=>").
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
      top = by_customer.min_by(20) { |id, total| [-total, id] }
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
