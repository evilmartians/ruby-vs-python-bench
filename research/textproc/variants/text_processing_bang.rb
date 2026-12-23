# frozen_string_literal: true
# replaces: TextProcessing
#
# text_processing_strip.rb plus one change in inline: the first gsub returns a
# new String this method owns, so the second and third substitutions run in
# place with gsub!. On a line without inline code or a link, gsub! leaves the
# string alone and returns nil, where gsub has to return a fresh copy. Python's
# re.sub returns the same str object when nothing matched, so this does the
# work Python does and no less. Same regexes, same order, same output.
require_relative "../../../web/ruby/workloads"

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

    def slugify(s) = s.downcase.gsub(/[^a-z0-9]+/, "-").delete_prefix("-").delete_suffix("-")

    def inline(s)
      s = s.gsub(/\*\*(.+?)\*\*/, '<strong>\1</strong>')
      s.gsub!(/`([^`]+)`/, '<code>\1</code>')
      s.gsub!(/\[([^\]]+)\]\(([^)]+)\)/, '<a href="\2">\1</a>')
      s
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
