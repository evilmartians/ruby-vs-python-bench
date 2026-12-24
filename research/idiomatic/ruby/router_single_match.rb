# frozen_string_literal: true
# The reviewer's alternative for Router (research/idiomatic/REVIEW.md): a match
# method that returns at the first hit, so the winning route is matched once,
# as in Python. Every miss runs Regexp#match. Load with -r to replace Router#run.
require_relative "../../../web/ruby/workloads"

class Workloads::Router
  def match(path)
    @routes.each do |route|
      if (m = route.regexp.match(path))
        return [route.index, m.named_captures]
      end
    end
    [-1, {}]
  end

  def run
    acc = 0
    @paths.each do |path|
      index, params = match(path)
      acc = Workloads.mix(acc, index + 1)
      params.each_value { |v| acc = Workloads.mix(acc, v.length) }
    end
    acc
  end
end
