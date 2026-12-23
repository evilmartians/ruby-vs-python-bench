# frozen_string_literal: true
# Whitespace split pieces, instructions per word. Deterministic estimate.
require_relative "insn"
require File.expand_path("../../web/ruby/workloads", __dir__)
bodies = Workloads::TextProcessing.new.instance_variable_get(:@posts).map { |p| p[:body] }
words = bodies.sum { |b| b.split.size }
puts "words per run #{words}"
{ "split" => -> { bodies.each(&:split) },
  "split(' ')" => -> { bodies.each { |b| b.split(" ") } },
  "split block" => -> { bodies.each { |b| b.split { } } },
  "each_char none" => -> { bodies.each { |b| b.count(" \n") } },
  "Array.new(words) of dups" => -> { bodies.each { |b| b.split.map(&:itself) } },
}.each { |k, f| n = Insn.per(20, &f); printf "%-26s %10d  %6.0f/word\n", k, n, n.to_f / words }
