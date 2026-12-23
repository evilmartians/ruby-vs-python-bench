def len(x) = x.length

def hot(a, n)
  return 0 if a.empty? # guards a as ArrayExact
  s = 0
  i = 0
  while i < n
    s += len(a)
    i += 1
  end
  s
end

def singleton_string = (+"abc").tap { |s| def s.tag = nil }

25.times { len([1, 2]) }
[[1], [1], [1], [1], singleton_string].each { |x| len(x) }

arr = [1, 2, 3]
40.times { hot(arr, 10) }
RubyVM::ZJIT.reset_stats!
200.times { hot(arr, 5_000) }
p RubyVM::ZJIT.stats.slice(:dynamic_send_count, :send_fallback_send_megamorphic)
