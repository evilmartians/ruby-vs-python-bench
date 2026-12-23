# frozen_string_literal: true
# Checks web workload variants: the checksum must equal Python's (recorded below,
# from opt/python-main on December 22, 2026), and reports objects allocated per
# run (deterministic, so it is safe to compare while other jobs load the machine).
#
# Usage (from anywhere): opt/ruby-master/bin/ruby --yjit web/ruby/variants/check.rb [variant.rb ...]
# With no arguments it checks every variant in this folder. Each variant runs in its
# own process: ruby -r VARIANT, so the variant replaces one class in Workloads.
require "rbconfig"

EXPECTED = {
  "JsonApi" => 26697224, "HtmlRender" => 46331, "Router" => 3339975284,
  "RequestParse" => 3910933858, "OrmHydrate" => 934668398, "ReportAggregate" => 855153012,
  "TextProcessing" => 123286811, "SessionSign" => 3114018251
}.freeze

if ENV["CHECK_CHILD"]
  require ENV.fetch("CHECK_CHILD") unless ENV["CHECK_CHILD"] == "-"
  require_relative "../workloads"
  name = ENV.fetch("CHECK_NAME")
  bench = Workloads.const_get(name).new
  3.times { bench.run } # warm up (and let a JIT compile)
  GC.start
  before = GC.stat(:total_allocated_objects)
  result = bench.run
  allocated = GC.stat(:total_allocated_objects) - before
  puts "#{result} #{allocated}"
  exit
end

variants = ARGV.empty? ? Dir[File.join(__dir__, "*.rb")].select { |f| File.read(f).match?(/^# replaces: /) } : ARGV
baseline = {}
failed = false
variants.sort.each do |file|
  file = File.expand_path(file)
  name = File.read(file)[/^# replaces: (\w+)/, 1] or abort("#{file}: no '# replaces: Name' line")
  baseline[name] ||= IO.popen({ "CHECK_CHILD" => "-", "CHECK_NAME" => name },
                              [RbConfig.ruby, "--yjit", __FILE__], &:read).split.map(&:to_i)
  sum, allocs = IO.popen({ "CHECK_CHILD" => file, "CHECK_NAME" => name },
                         [RbConfig.ruby, "--yjit", __FILE__], &:read).split.map(&:to_i)
  ok = sum == EXPECTED.fetch(name)
  failed ||= !ok
  printf("%-4s %-16s %-34s checksum=%-11d allocs/run=%-7d (baseline %d)\n",
         ok ? "ok" : "FAIL", name, File.basename(file), sum, allocs, baseline[name][1])
end
exit(failed ? 1 : 0)
