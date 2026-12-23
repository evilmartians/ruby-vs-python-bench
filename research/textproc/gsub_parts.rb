# frozen_string_literal: true
# Where the instructions of one gsub stage go: search only vs static replacement vs template vs block.
# Usage: ruby gsub_parts.rb   Deterministic estimate (instructions retired per full pass).
require_relative "insn"
require File.expand_path("../../web/ruby/workloads", __dir__)
tp = Workloads::TextProcessing.new
posts = tp.instance_variable_get(:@posts)
esc = posts.map { |p| ERB::Util.html_escape(p[:body]) }
lines = esc.flat_map { |e| e.split("\n") }
ins = lines.map { |l| l.start_with?("## ") ? l[3..] : l.start_with?("# ") ? l[2..] : l }
htmls = posts.map { |p| tp.markdown(p[:body]) }
hit = ins.select { |l| l.include?("**") }
miss = ins.reject { |l| l.include?("**") }
B = /\*\*(.+?)\*\*/
T = /<[^>]+>/
printf "lines %d, with a bold %d, matches of TAG %d\n", ins.size, hit.size, htmls.sum { |h| h.scan(T).size }
rows = {
  "bold match? all"       => -> { ins.each { |l| l.match?(B) } },
  "bold =~ all"           => -> { ins.each { |l| l =~ B } },
  "bold gsub static all"  => -> { ins.each { |l| l.gsub(B, "<strong>x</strong>") } },
  "bold gsub tmpl all"    => -> { ins.each { |l| l.gsub(B, '<strong>\1</strong>') } },
  "bold gsub block all"   => -> { ins.each { |l| l.gsub(B) { "<strong>#{$1}</strong>" } } },
  "bold sub tmpl all"     => -> { ins.each { |l| l.sub(B, '<strong>\1</strong>') } },
  "bold gsub tmpl miss"   => -> { miss.each { |l| l.gsub(B, '<strong>\1</strong>') } },
  "bold dup miss"         => -> { miss.each { |l| l.dup } },
  "bold gsub tmpl hit"    => -> { hit.each { |l| l.gsub(B, '<strong>\1</strong>') } },
  "tag match? count"      => -> { htmls.each { |h| p = 0; p = $~.end(0) while h.match(T, p) } },
  "tag gsub ''"           => -> { htmls.each { |h| h.gsub(T, "") } },
  "tag gsub! dup"         => -> { htmls.each { |h| h.dup.gsub!(T, "") } },
  "tag scan"              => -> { htmls.each { |h| h.scan(T) } },
  "tag split"             => -> { htmls.each { |h| h.split(T) } },
}
rows.each { |k, f| printf "%-22s %12d\n", k, Insn.per(20, &f) }
