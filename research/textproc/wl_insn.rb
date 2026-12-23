# Instructions per run of any web workload, after warm-up. Deterministic estimate.
require_relative "insn"
require File.expand_path("../../web/ruby/workloads", __dir__)
ARGV.each do |name|
  b = Workloads.const_get(name).new
  20.times { b.run }
  printf "%-16s %12d %12d\n", name, Insn.per(20) { b.run }, Insn.per(20) { b.run }
end
