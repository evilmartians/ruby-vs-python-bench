# Microbenchmark for "ZJIT: Use the static receiver type when the profile is skewed
# megamorphic". Not run. Compare stock master and the patched build with
#   ruby --zjit --zjit-stats-quiet zjit_skewed_megamorphic.rb
# and read dynamic_send_count / send_fallback_send_megamorphic, or time it.
#
# `len` is called with ten receiver classes, mostly Arrays of many sizes, so the
# profile of `x.length` is skewed megamorphic. In `hot`, len is inlined and its
# argument is an array literal (statically ArrayExact), yet stock ZJIT keeps the
# inlined `x.length` as a megamorphic Send.
def len(x) = x.length

others = [{}, "s", :sym, 1..2, Struct.new(:length).new(1), "t".b, {a: 1}, Object.new.tap { def _1.length = 0 }, [].lazy]
40.times { |i| len(Array.new(i)) }
others.each { |o| len(o) rescue nil }

def hot
  n = 0
  i = 0
  while i < 1_000_000
    n += len([i, i])
    i += 1
  end
  n
end

t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
p hot
p hot
warn "#{((Process.clock_gettime(Process::CLOCK_MONOTONIC) - t) * 1000).round} ms"
if defined?(RubyVM::ZJIT) && RubyVM::ZJIT.enabled? && RubyVM::ZJIT.respond_to?(:stats)
  s = RubyVM::ZJIT.stats
  warn "dynamic_send_count=#{s[:dynamic_send_count]} send_megamorphic=#{s[:send_fallback_send_megamorphic]}"
end
