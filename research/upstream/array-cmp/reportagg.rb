# Runs ReportAggregate from web/ruby/workloads.rb N times and prints the checksum.
# usage: ruby reportagg.rb [iterations]
require_relative "../../../web/ruby/workloads"
w = Workloads::ReportAggregate.new
n = (ARGV[0] || 200).to_i
sum = nil
n.times { sum = w.run }
puts sum
