# Differential check for Array#sum and #count: prints every result exactly (Floats as their
# 64-bit pattern, so -0.0, NaN payloads and the last bit of Kahan-Babuska compensation show).
# Compare the output of two builds/modes with diff. Deterministic (fixed seed).
# Runs each case twice in a method, after 30 warm-up calls, so the JITs compile the callers.
def fmt(v)
  case v
  when Float then "F#{[v].pack('G').unpack1('H*')}"
  when Complex then "C(#{fmt(v.real)},#{fmt(v.imaginary)})"
  else "#{v.class}:#{v.inspect}"
  end
end

def run(a, init)
  out = []
  out << (init.equal?(:none) ? a.sum : a.sum(init))
  out << (init.equal?(:none) ? a.sum { |x| x } : a.sum(init) { |x| x })
  out << (init.equal?(:none) ? a.sum { |x| x.is_a?(Float) ? x : x * 1 } : a.sum(init) { |x| x.is_a?(Float) ? x : x * 1 })
  out.map { |v| fmt(v) }
rescue => e
  ["#{e.class}: #{e.message}"]
end

rng = Random.new(20261222)
specials = [0.0, -0.0, Float::INFINITY, -Float::INFINITY, Float::NAN, Float::MIN, -Float::MIN,
            Float::MAX, -Float::MAX, 5e-324, -5e-324, 1e16, -1e16, 1e-16, 0.1, 0.2, 0.3]
gen_float = -> {
  case rng.rand(6)
  when 0 then specials.sample(random: rng)
  when 1 then rng.rand * 10.0**rng.rand(-20..20) * (rng.rand(2).zero? ? 1 : -1)
  when 2 then rng.rand(-1000..1000) / 7.0
  else rng.rand * 2 - 1
  end
}
gen_mixed = -> {
  case rng.rand(9)
  when 0 then rng.rand(-100..100)
  when 1 then 2**rng.rand(60..70) * (rng.rand(2).zero? ? 1 : -1)
  when 2 then Rational(rng.rand(-50..50), rng.rand(1..9))
  when 3 then Complex(rng.rand(-5..5), rng.rand(-5..5))
  when 4 then (2**62 - 1)
  else gen_float.()
  end
}
cases = []
400.times { cases << Array.new(rng.rand(0..40)) { gen_float.() } }
300.times { cases << Array.new(rng.rand(0..20)) { gen_mixed.() } }
100.times { cases << Array.new(rng.rand(0..20)) { rng.rand(2).zero? ? (2**62 - rng.rand(10)) : rng.rand(-10..10) } }
50.times  { cases << Array.new(rng.rand(1..10)) { rng.rand(-10..10) } + [gen_float.()] + Array.new(rng.rand(0..5)) { gen_mixed.() } }
inits = [:none, 0, 10, 2**64, 0.0, -0.0, 1.5, Float::NAN, Rational(1, 3), Complex(0, 1)]

def all(cases, inits)
  r = []
  cases.each do |a|
    inits.each { |init| r << run(a, init) }
    r << [a.count, a.count(a.first), a.count { |x| x.is_a?(Float) && x > 0 }].map { |v| fmt(v) }
  end
  r
end
30.times { all(cases.first(5), inits) }
res = all(cases, inits)
res2 = all(cases, inits)
abort "unstable between calls" unless res == res2
res.each { |line| puts line.join(" ") }
