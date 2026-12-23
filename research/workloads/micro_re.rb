require "/Users/irinanazarova/Projects/ruby-vs-python-bench/web/ruby/workloads"
r = Workloads::Router.new
res = r.instance_variable_get(:@routes).map(&:last); paths = r.instance_variable_get(:@paths)
def t(label) = (GC.start; t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC); 5.times { yield }; puts "#{label}: #{((Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 200).round(2)}ms/pass")
3.times do
t("match") { paths.each { |p| res.each { |re| re.match(p) } } }
t("=~   ") { paths.each { |p| res.each { |re| re =~ p } } }
t("match?") { paths.each { |p| res.each { |re| re.match?(p) } } }
t("empty") { paths.each { |p| res.each { |re| re } } }
end
