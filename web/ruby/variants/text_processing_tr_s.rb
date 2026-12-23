# frozen_string_literal: true
# replaces: TextProcessing
#
# text_processing_strip.rb, with the separator runs replaced by
# String#tr_s("^a-z0-9", "-") instead of gsub(/[^a-z0-9]+/, "-"). tr_s is Ruby's
# translate-and-squeeze: every character outside a-z0-9 becomes "-" and each
# run of them collapses to one, which is what the regex does, for any input.
# BORDERLINE: Python has no tr_s (str.translate cannot squeeze), so this uses a
# primitive the Python side lacks for one of the three steps of slugify. Report
# it separately from text_processing_strip.rb.
require_relative "../workloads"

module Workloads
  remove_const(:TextProcessing) if const_defined?(:TextProcessing, false)

  class TextProcessing
    def initialize
      rng = Rng.new(7)
      @posts = Array.new(150) do
        title = "#{Workloads.sentence(rng, 6)} & #{rng.pick(WORDS)}"
        lines = Array.new(12) do
          case rng.int(5)
          when 0 then "# #{Workloads.sentence(rng, 4)}"
          when 1 then "## #{Workloads.sentence(rng, 5)}"
          else
            "#{Workloads.sentence(rng, 8)} **#{rng.pick(WORDS)}** with `#{rng.pick(WORDS)}` " \
              "and [#{rng.pick(WORDS)}](https://example.com/#{rng.int(999)}) #{Workloads.sentence(rng, 6)}"
          end
        end
        { title: title, body: lines.join("\n") }
      end
    end

    def slugify(s) = s.downcase.tr_s("^a-z0-9", "-").delete_prefix("-").delete_suffix("-")

    def inline(s)
      s.gsub(/\*\*(.+?)\*\*/, '<strong>\1</strong>')
       .gsub(/`([^`]+)`/, '<code>\1</code>')
       .gsub(/\[([^\]]+)\]\(([^)]+)\)/, '<a href="\2">\1</a>')
    end

    def markdown(text)
      ERB::Util.html_escape(text).split("\n").map do |line|
        if line.start_with?("## ") then "<h2>#{inline(line[3..])}</h2>"
        elsif line.start_with?("# ") then "<h1>#{inline(line[2..])}</h1>"
        else "<p>#{inline(line)}</p>"
        end
      end.join("\n")
    end

    def excerpt(html, n)
      text = html.gsub(/<[^>]+>/, "")
      return text if text.length <= n
      cut = text[0, n]
      "#{cut[0, cut.rindex(" ") || n]}..."
    end

    def run
      acc = 0
      @posts.each do |post|
        html = markdown(post[:body])
        acc = Workloads.mix(acc, slugify(post[:title]).length)
        acc = Workloads.mix(acc, html.length + post[:body].split.size)
        acc = Workloads.mix(acc, excerpt(html, 140).length)
      end
      acc
    end
  end
end
