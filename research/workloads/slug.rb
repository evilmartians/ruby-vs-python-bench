require "/Users/irinanazarova/Projects/ruby-vs-python-bench/web/ruby/workloads"
tp = Workloads::TextProcessing.new
posts = tp.instance_variable_get(:@posts); titles = posts.map { |p| p[:title] }; bodies = posts.map { |p| p[:body] }
def t(l, n = 100) = (r = yield; t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC); n.times { yield }; printf("%-34s %8.1f us\n", l, (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1e6 / n); r)
2.times do
a = t("slug regex strip") { titles.map { |s| s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "") } }
b = t("slug delete_prefix/suffix") { titles.map { |s| s.downcase.gsub(/[^a-z0-9]+/, "-").delete_prefix("-").delete_suffix("-") } }
c = t("slug gsub! chain") { titles.map { |s| s = s.downcase; s.gsub!(/[^a-z0-9]+/, "-"); s.delete_prefix!("-"); s.delete_suffix!("-"); s } }
t("downcase only") { titles.map { |s| s.downcase } }
t("first gsub only") { titles.map { |s| s.downcase.gsub(/[^a-z0-9]+/, "-") } }
t("tr_s alt (different algo)") { titles.map { |s| s.downcase.tr_s("^a-z0-9", "-") } }
raise unless a == b && a == c
t("split.size", 20) { bodies.map { |b| b.split.size } }
t("split(' ').size", 20) { bodies.map { |b| b.split(" ").size } }
end
