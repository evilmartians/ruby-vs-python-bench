# Microbenchmark for Array#<=>. Meant for instruction counts:
#   /usr/bin/time -l ruby microbench.rb CASE N    (subtract N=0 for startup)
# or wall clock with the same arguments after the machine is quiet.
#
# Cases:
#   loop        empty loop overhead (the 2 iterations below with no compare)
#   int2        [i, i] <=> [j, j], differs at index 0  (the sort_by key shape)
#   int2tie     differs at index 1
#   str2        ["a..", "b.."] pairs of short Strings
#   mixed       [Integer, String] pairs, tie on the Integer
#   float2      [1.5, 2.0] pairs of Floats (NaN still returns nil)
#   nested      [[1, 2], 3] pairs (falls back to the guarded loop)
#   sym1        [:a] <=> [:b]: one Symbol, nothing to skip (worst case for the patch)
#   sym2        [:a, 1] <=> [:a, 2]: guard still entered, the Integer pair skips the call
#   int10tie    10 equal Integers, then a difference (long common prefix)
#   int10sym    10 equal Integers, then a Symbol pair (the prefix must not be compared twice)
#   sortby      sort_by { [-total, id] } on 200 pairs, like ReportAggregate
#   sort        Array#sort on 200 two-element Integer arrays
#   max         Array#max on 200 two-element Integer arrays
kase = ARGV[0] || "int2"
n = (ARGV[1] || 1_000_000).to_i

a1 = [-1000, 5];    b1 = [-999, 5]
t1 = [-1000, 5];    u1 = [-1000, 6]
s1 = ["alpha", "beta"]; s2 = ["alphb", "beta"]
m1 = [7, "beta"];   m2 = [7, "betb"]
f1 = [1.5, 2.0];    f2 = [1.25, 2.0]
n1 = [[1, 2], 3];   n2 = [[1, 3], 3]
y1 = [:a];         y2 = [:b]
z1 = [:a, 1];      z2 = [:a, 2]
l1 = Array.new(10, 42) + [1]; l2 = Array.new(10, 42) + [2]
q1 = Array.new(10, 42) + [:a]; q2 = Array.new(10, 42) + [:b]

rng = 12345
pairs = Array.new(200) { |i| rng = (rng * 1103515245 + 12345) & 0x7fffffff; [i, 500 + rng % 100_000] }
keys = pairs.map { |id, total| [-total, id] }

case kase
when "loop"     then i = 0; while i < n; i += 1; end
when "int2"     then i = 0; while i < n; a1 <=> b1; i += 1; end
when "int2tie"  then i = 0; while i < n; t1 <=> u1; i += 1; end
when "str2"     then i = 0; while i < n; s1 <=> s2; i += 1; end
when "mixed"    then i = 0; while i < n; m1 <=> m2; i += 1; end
when "float2"   then i = 0; while i < n; f1 <=> f2; i += 1; end
when "nested"   then i = 0; while i < n; n1 <=> n2; i += 1; end
when "sym1"     then i = 0; while i < n; y1 <=> y2; i += 1; end
when "sym2"     then i = 0; while i < n; z1 <=> z2; i += 1; end
when "int10tie" then i = 0; while i < n; l1 <=> l2; i += 1; end
when "int10sym" then i = 0; while i < n; q1 <=> q2; i += 1; end
when "sortby"   then i = 0; while i < n; pairs.sort_by { |id, total| [-total, id] }; i += 1; end
when "sortbykeys" then i = 0; while i < n; pairs.map { |id, total| [-total, id] }; i += 1; end
when "sort"     then i = 0; while i < n; keys.sort; i += 1; end
when "max"      then i = 0; while i < n; keys.max; i += 1; end
else abort "unknown case #{kase}"
end
