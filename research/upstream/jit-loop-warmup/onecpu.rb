# Loaded with -r: makes the k-nucleotide port count in one process, so the
# once-called count_frequencies runs in the process we measure.
require "etc"
module Etc; def self.nprocessors = 1; end
