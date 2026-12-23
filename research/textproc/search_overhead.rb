# frozen_string_literal: true
# Per-call overhead of a regexp search on a tiny input. Deterministic estimate (instructions).
require_relative "insn"
T = /<[^>]+>/
S = "<a>".dup
E = "".dup
A = Array.new(1000, S)
printf "%-28s %8d\n", "loop only", Insn.per(50) { A.each { |s| s } } / 1000
printf "%-28s %8d\n", "match? '<a>'", Insn.per(50) { A.each { |s| s.match?(T) } } / 1000
printf "%-28s %8d\n", "=~ '<a>'", Insn.per(50) { A.each { |s| s =~ T } } / 1000
printf "%-28s %8d\n", "gsub '<a>' -> ''", Insn.per(50) { A.each { |s| s.gsub(T, "") } } / 1000
printf "%-28s %8d\n", "dup '<a>'", Insn.per(50) { A.each(&:dup) } / 1000
B = "<a>" * 1000
printf "%-28s %8d\n", "gsub 1000x'<a>' per match", Insn.per(50) { B.gsub(T, "") } / 1000
C = "<a>xxxxxxxxxxxxxxxxxxxx" * 1000
printf "%-28s %8d\n", "gsub 1000x'<a>'+20 per match", Insn.per(50) { C.gsub(T, "") } / 1000
