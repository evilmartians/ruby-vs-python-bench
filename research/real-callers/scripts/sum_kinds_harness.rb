require File.expand_path("lib/harness", ENV.fetch("RUBY_BENCH_DIR"))
SUM_KINDS = Hash.new(0)
module SumKinds
  def sum(*a, &b)
    return super unless b && $sum_on
    super(*a) { |x| r = b.call(x); SUM_KINDS["init=#{a.empty? ? 'none' : a[0].class} value=#{r.class}"] += 1; r }
  end
end
Array.prepend(SumKinds)
def run_benchmark(_hint, **)
  yield
  $sum_on = true
  yield
  $sum_on = false
  File.write(ENV.fetch("COUNT_OUT"), SUM_KINDS.sort_by { |k, v| -v }.map { |k, v| "#{v}\t#{k}" }.join("\n") + "\n")
end
