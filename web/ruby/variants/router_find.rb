# frozen_string_literal: true
# replaces: Router
#
# As router_match_p.rb, with each route as a small value object that knows its
# position (Route = Data.define(:index, :regexp)), found with Array#find. Under
# YJIT and ZJIT, Array#find is Ruby code compiled together with its block;
# Array#index with a block is a C function that calls the block per element.
require_relative "../workloads"

module Workloads
  remove_const(:Router) if const_defined?(:Router, false)

  class Router
    RESOURCES = %w[users posts comments orders products invoices teams projects
                   tickets events].freeze

    Route = Data.define(:index, :regexp)

    def initialize
      patterns = []
      RESOURCES.each do |r|
        patterns << "/#{r}" << "/#{r}/new" << "/#{r}/:id" << "/#{r}/:id/edit"
      end
      patterns << "/users/:user_id/posts/:id" << "/teams/:team_id/projects/:project_id/tickets/:id"
      patterns << "/orders/:order_id/invoices/:id/download" << "/search/:query/page/:page"
      @routes = patterns.each_with_index.map do |pat, i|
        source = pat.gsub(/:(\w+)/) { "(?<#{$1}>[^/]+)" }
        Route.new(i, Regexp.new("\\A#{source}\\z"))
      end
      rng = Rng.new(3)
      @paths = Array.new(1000) do
        pat = patterns[rng.int(patterns.size + 3)] || "/missing/#{rng.int(100)}"
        pat.gsub(/:\w+/) { (1 + rng.int(99999)).to_s }
      end
    end

    def run
      acc = 0
      @paths.each do |path|
        route = @routes.find { |r| r.regexp.match?(path) }
        params = route ? route.regexp.match(path).named_captures : {}
        acc = Workloads.mix(acc, (route ? route.index : -1) + 1)
        params.each_value { |v| acc = Workloads.mix(acc, v.length) }
      end
      acc
    end
  end
end
