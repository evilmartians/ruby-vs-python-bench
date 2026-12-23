require "/Users/irinanazarova/Projects/ruby-vs-python-bench/web/ruby/workloads"
tp = Workloads::TextProcessing.new
posts = tp.instance_variable_get(:@posts)
bodies = posts.map { |p| p[:body] }; titles = posts.map { |p| p[:title] }
esc = bodies.map { |b| ERB::Util.html_escape(b) }
lines = esc.flat_map { |e| e.split("\n") }
htmls = bodies.map { |b| tp.markdown(b) }
def t(l, n = 30) = (yield; t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC); n.times { yield }; printf("%-22s %8.1f us\n", l, (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1e6 / n))
2.times do
t("escape") { bodies.each { |b| ERB::Util.html_escape(b) } }
t("split lines") { esc.each { |e| e.split("\n") } }
t("bold") { lines.each { |l| l.gsub(/\*\*(.+?)\*\*/, '<strong>\1</strong>') } }
t("code") { lines.each { |l| l.gsub(/`([^`]+)`/, '<code>\1</code>') } }
t("link") { lines.each { |l| l.gsub(/\[([^\]]+)\]\(([^)]+)\)/, '<a href="\2">\1</a>') } }
t("markdown total") { bodies.each { |b| tp.markdown(b) } }
t("slugify") { titles.each { |s| tp.slugify(s) } }
t("word split") { bodies.each { |b| b.split.size } }
t("excerpt") { htmls.each { |h| tp.excerpt(h, 140) } }
t("tag strip") { htmls.each { |h| h.gsub(/<[^>]+>/, "") } }
t("run") { tp.run }
puts
end
