# Parallel CPU workloads: ruby par.rb WORKLOAD MODE WORKERS SIZE
# MODE: threads | ractors | processes. Work is split into 48 tasks; worker w runs tasks w, w+W, ...
# Prints: workload mode workers seconds result (seconds = parallel section only).
Warning[:experimental] = false
T = 48

def mandel(size, t, _dna)
  n = size; count = 0; y = t
  while y < n
    ci = 2.0 * y / n - 1.0; x = 0
    while x < n
      cr = 2.0 * x / n - 1.5; zr = zi = 0.0; i = 0; inside = true
      while i < 50
        tr = zr * zr - zi * zi + cr; zi = 2.0 * zr * zi + ci; zr = tr
        if zr * zr + zi * zi > 4.0 then inside = false; break end
        i += 1
      end
      count += 1 if inside
      x += 1
    end
    y += T
  end
  count
end

def fact(n) = (2..n).reduce(1, :*)

def fannkuch(n, t, _dna)
  total = fact(n); lo = total * t / T; hi = total * (t + 1) / T
  items = (0...n).to_a; k = lo; perm = []
  (n - 1).downto(0) { |i| f = fact(i); perm << items.delete_at(k / f); k %= f }
  flips_sum = flips_max = 0
  (hi - lo).times do
    p = perm.dup; flips = 0; first = p[0]
    while first != 0
      p[0, first + 1] = p[0, first + 1].reverse; flips += 1; first = p[0]
    end
    flips_sum += flips
    flips_max = flips if flips > flips_max
    i = n - 2
    i -= 1 while i >= 0 && perm[i] >= perm[i + 1]
    break if i < 0
    j = n - 1
    j -= 1 while perm[j] <= perm[i]
    perm[i], perm[j] = perm[j], perm[i]
    perm[i + 1..] = perm[i + 1..].reverse
  end
  [flips_sum, flips_max]
end

def bottom_up(d) = d > 0 ? [bottom_up(d - 1), bottom_up(d - 1)] : [nil, nil]

def check(tree)
  l, r = tree
  l.nil? ? 1 : 1 + check(l) + check(r)
end

def trees(size, _t, _dna) = (0...size).sum { check(bottom_up(14)) }

def make_dna(n)
  x = 42; s = +""
  n.times { x = (x * 1103515245 + 12345) & 0x7fffffff; s << "ACGT"[(x >> 16) & 3] }
  s
end

def kmers(_size, t, dna)
  n = dna.size - 5; lo = n * t / T; hi = n * (t + 1) / T
  counts = Hash.new(0); i = lo
  while i < hi
    counts[dna[i, 6]] += 1; i += 1
  end
  counts
end

def worker(name, size, w, nw, dna) = (w...T).step(nw).map { |t| __send__(name, size, t, dna) }

def combine(name, parts)
  flat = parts.flatten(1)
  case name
  when "fannkuch" then [flat.sum(&:first), flat.map(&:last).max]
  when "kmers"
    out = Hash.new(0); flat.each { |h| h.each { |k, v| out[k] += v } }
    out.sort.first(3) + [out.size]
  else flat.sum
  end
end

name, mode, nw, size = ARGV[0], ARGV[1], ARGV[2].to_i, ARGV[3].to_i
kern = { "mandelbrot" => "mandel", "fannkuch" => "fannkuch", "trees" => "trees", "kmers" => "kmers" }.fetch(name)
dna = name == "kmers" ? Ractor.make_shareable(make_dna(size).freeze) : nil
t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
parts =
  case mode
  when "threads"
    (0...nw).map { |w| Thread.new { worker(kern, size, w, nw, dna) } }.map(&:value)
  when "ractors"
    (0...nw).map { |w| Ractor.new(kern, size, w, nw, dna) { |k, s, ww, n, d| worker(k, s, ww, n, d) } }.map(&:value)
  when "processes"
    (0...nw).map do |w|
      rd, wr = IO.pipe
      pid = fork { rd.close; wr.write(Marshal.dump(worker(kern, size, w, nw, dna))); wr.close; exit!(0) }
      wr.close; [pid, rd]
    end.map { |pid, rd| data = rd.read; rd.close; Process.wait(pid); Marshal.load(data) }
  end
el = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0
puts [name, mode, nw, format("%.3f", el), combine(name, parts).inspect].join(" ")
