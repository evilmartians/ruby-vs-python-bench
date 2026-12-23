# frozen_string_literal: true
# Effect of an unknown code range on downcase and friends. Deterministic estimate.
require_relative "insn"
require File.expand_path("../../web/ruby/workloads", __dir__)
tp = Workloads::TextProcessing.new
titles = tp.instance_variable_get(:@posts).map { |p| p[:title] }
known = titles.map { |t| t.dup.tap(&:ascii_only?) }
printf "%-28s %10d\n", "downcase (cr unknown)", Insn.per(20) { titles.each(&:downcase) }
printf "%-28s %10d\n", "downcase (cr known 7bit)", Insn.per(20) { known.each(&:downcase) }
printf "%-28s %10d\n", "downcase(:ascii) unknown", Insn.per(20) { titles.each { |t| t.downcase(:ascii) } }
printf "%-28s %10d\n", "ascii_only? scan", Insn.per(20) { titles.each { |t| t.dup.ascii_only? } }
printf "%-28s %10d\n", "dup only", Insn.per(20) { titles.each(&:dup) }
d = titles.map(&:downcase); dk = known.map(&:downcase)
printf "%-28s %10d\n", "slug gsub on unknown-cr", Insn.per(20) { d.each { |s| s.gsub(/[^a-z0-9]+/, "-") } }
printf "%-28s %10d\n", "slug gsub on known-cr", Insn.per(20) { dk.each { |s| s.gsub(/[^a-z0-9]+/, "-") } }
s = "#{titles[0]} x"
p [:interp_cr_7bit?, Ractor.respond_to?(:x), ObjectSpace.respond_to?(:dump)]
require "objspace"
puts ObjectSpace.dump("#{titles[0]} & #{titles[1]}")[/"coderange":"\w+"/] || "coderange: unknown"
puts ObjectSpace.dump(titles[0].downcase)[/"coderange":"\w+"/] || "downcase coderange: unknown"
puts ObjectSpace.dump(ERB::Util.html_escape(titles[0]+"<"))[/"coderange":"\w+"/] || "html_escape coderange: unknown"
