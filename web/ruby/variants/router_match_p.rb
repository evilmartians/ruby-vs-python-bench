# frozen_string_literal: true
# replaces: Router
#
# Find the route with Regexp#match? (no MatchData, no $~), then match the one
# route that hit to read its params. Same routes, same order, same first-match
# rule as workloads.rb; the hit is matched twice, misses once.
require_relative "../workloads"

module Workloads
  remove_const(:Router) if const_defined?(:Router, false)

  class Router
    RESOURCES = %w[users posts comments orders products invoices teams projects
                   tickets events].freeze

    def initialize
      patterns = []
      RESOURCES.each do |r|
        patterns << "/#{r}" << "/#{r}/new" << "/#{r}/:id" << "/#{r}/:id/edit"
      end
      patterns << "/users/:user_id/posts/:id" << "/teams/:team_id/projects/:project_id/tickets/:id"
      patterns << "/orders/:order_id/invoices/:id/download" << "/search/:query/page/:page"
      @routes = patterns.map do |pat|
        source = pat.gsub(/:(\w+)/) { "(?<#{$1}>[^/]+)" }
        Regexp.new("\\A#{source}\\z")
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
        index = @routes.index { |re| re.match?(path) }
        params = index ? @routes[index].match(path).named_captures : {}
        acc = Workloads.mix(acc, (index || -1) + 1)
        params.each_value { |v| acc = Workloads.mix(acc, v.length) }
      end
      acc
    end
  end
end
