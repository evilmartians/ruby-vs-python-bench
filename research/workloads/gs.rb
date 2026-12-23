require "/Users/irinanazarova/Projects/ruby-vs-python-bench/web/ruby/workloads"
tp = Workloads::TextProcessing.new
lines = tp.instance_variable_get(:@posts).flat_map { |p| ERB::Util.html_escape(p[:body]).split("\n") }
BOLD = /\*\*(.+?)\*\*/
def t(l, n = 40) = (r = yield; t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC); n.times { yield }; printf("%-30s %8.1f us\n", l, (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1e6 / n); r)
2.times do
a = t("gsub '\\1'") { lines.map { |l| l.gsub(BOLD, '<strong>\1</strong>') } }
b = t("gsub block $1") { lines.map { |l| l.gsub(BOLD) { "<strong>#{$1}</strong>" } } }
c = t("dup.gsub!") { lines.map { |l| s = l.dup; s.gsub!(BOLD, '<strong>\1</strong>'); s } }
d = t("match? then gsub") { lines.map { |l| BOLD.match?(l) ? l.gsub(BOLD, '<strong>\1</strong>') : l } }
t("BOLD.match? only") { lines.map { |l| BOLD.match?(l) } }
t("scan only") { lines.map { |l| l.scan(BOLD) } }
t("index('**')") { lines.map { |l| l.index("**") } }
t("gsub plain str no match") { lines.map { |l| l.gsub("~~~", "x") } }
t("dup") { lines.map { |l| l.dup } }
t("+ ''") { lines.map { |l| l + "" } }
raise unless a == b && a == c && a == d
end
