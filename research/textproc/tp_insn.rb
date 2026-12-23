# frozen_string_literal: true
# TextProcessing stage by stage, in instructions retired per full run (all 150 posts).
# Usage: ruby [--yjit] tp_insn.rb [variant.rb]   Deterministic estimate, not timing.
require_relative "insn"
require ARGV[0] ? File.expand_path(ARGV[0]) : File.expand_path("../../web/ruby/workloads", __dir__)
tp = Workloads::TextProcessing.new
posts = tp.instance_variable_get(:@posts)
bodies = posts.map { |p| p[:body] }; titles = posts.map { |p| p[:title] }
esc = bodies.map { |b| ERB::Util.html_escape(b) }
lines = esc.flat_map { |e| e.split("\n") }
ins = lines.map { |l| l.start_with?("## ") ? l[3..] : l.start_with?("# ") ? l[2..] : l }
b1 = ins.map { |l| l.gsub(/\*\*(.+?)\*\*/, '<strong>\1</strong>') }
b2 = b1.map { |l| l.gsub(/`([^`]+)`/, '<code>\1</code>') }
htmls = bodies.map { |b| tp.markdown(b) }
down = titles.map(&:downcase)
dashed = down.map { |s| s.gsub(/[^a-z0-9]+/, "-") }
stripped = htmls.map { |h| h.gsub(/<[^>]+>/, "") }
N = 20
rows = {
  "escape"        => -> { bodies.each { |b| ERB::Util.html_escape(b) } },
  "split lines"   => -> { esc.each { |e| e.split("\n") } },
  "line dispatch" => -> { lines.each { |l| l.start_with?("## ") ? l[3..] : l.start_with?("# ") ? l[2..] : l } },
  "gsub bold"     => -> { ins.each { |l| l.gsub(/\*\*(.+?)\*\*/, '<strong>\1</strong>') } },
  "gsub code"     => -> { b1.each { |l| l.gsub(/`([^`]+)`/, '<code>\1</code>') } },
  "gsub link"     => -> { b2.each { |l| l.gsub(/\[([^\]]+)\]\(([^)]+)\)/, '<a href="\2">\1</a>') } },
  "inline total"  => -> { ins.each { |l| tp.inline(l) } },
  "markdown"      => -> { bodies.each { |b| tp.markdown(b) } },
  "slug downcase" => -> { titles.each(&:downcase) },
  "slug gsub"     => -> { down.each { |s| s.gsub(/[^a-z0-9]+/, "-") } },
  "slug trim"     => -> { dashed.each { |s| s.gsub(/\A-+|-+\z/, "") } },
  "slugify"       => -> { titles.each { |s| tp.slugify(s) } },
  "word split"    => -> { bodies.each { |b| b.split.size } },
  "tag strip"     => -> { htmls.each { |h| h.gsub(/<[^>]+>/, "") } },
  "excerpt"       => -> { htmls.each { |h| tp.excerpt(h, 140) } },
  "run"           => -> { tp.run },
}
rows.each { |k, f| printf "%-14s %12d\n", k, Insn.per(N, &f) }
