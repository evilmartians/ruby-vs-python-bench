# Patch 7 check: Takashi Kokubun's "ZJIT: Compile and recompile back-edge-hot ISEQs promptly"
# (9f3de1e72 on k0kubun/ruby zjit-headline20 as fetched December 23, 2026; the issue draft cites
# it as 98b8881e73, before a rebase) against its parent and master 8b26712bad, all --zjit, -O3.
# Mandelbrot: AWFY harness, 12 outer iterations, inner size 220, per-iteration times.
# k-nucleotide port: one worker, 5M-nucleotide input, whole-process seconds.
# Each round runs every build once, after the quiet gate (1-min load < 3 three times, 30 s apart).
require "json"
B = File.expand_path("../..", __dir__)
BUILDS = { "master" => "ruby-master-fresh", "parent" => "ruby-k0-backedge-parent", "backedge" => "ruby-k0-backedge" }
ROUNDS = Integer(ARGV[0] || 5)
OUT = File.join(__dir__, "out", "time-backedge")
def load1 = `sysctl -n vm.loadavg`.split[1].to_f
def quiet
  n = 0
  while n < 3
    load1 < 3 ? n += 1 : n = 0
    sleep 30
  end
  `uptime`.strip
end
mandel = Hash.new { |h, k| h[k] = [] }
knuc = Hash.new { |h, k| h[k] = [] }
log = File.open("#{OUT}.log", "a")
ROUNDS.times do |r|
  u = quiet
  log.puts "round #{r + 1} quiet: #{u}"
  BUILDS.to_a.rotate(r).each do |name, dir|
    ruby = "#{B}/opt/#{dir}/bin/ruby"
    o = `cd #{B}/src/awfy/benchmarks/Ruby && #{ruby} --zjit harness.rb Mandelbrot 12 220 2>&1`
    t = o.scan(/runtime: (\d+)us/).flatten.map { _1.to_i / 1000.0 }
    raise "#{name}: #{o[-300..]}" unless t.size == 12
    mandel[name] << t
    s = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    ok = system("cd #{B}/benchmarksgame && #{ruby} --zjit -r#{B}/research/upstream/jit-loop-warmup/onecpu.rb variants/knucleotide-ruby-py3port.rb < input/fasta5000000.txt > /dev/null")
    raise "knuc #{name}" unless ok
    knuc[name] << Process.clock_gettime(Process::CLOCK_MONOTONIC) - s
    log.puts "  #{name}: mandelbrot #{t.map { _1.round(1) }.inspect} knuc #{knuc[name].last.round(2)} s"
    log.flush
  end
  log.puts "after round #{r + 1}: #{`uptime`.strip}"
end
med = ->(a) { s = a.sort; s.size.odd? ? s[s.size / 2] : (s[s.size / 2 - 1] + s[s.size / 2]) / 2.0 }
File.open("#{OUT}.md", "w") do |f|
  f.puts "# Mandelbrot (ms per iteration, median of #{ROUNDS} processes) and k-nucleotide (s), --zjit"
  f.puts File.read("#{OUT}.log").lines.grep(/quiet:/).map { "  " + _1.sub(/^round \d+ quiet: /, "") }.join
  f.puts "| iteration | #{BUILDS.keys.join(' | ')} |\n|---|#{(['---:'] * BUILDS.size).join('|')}|"
  12.times { |i| f.puts "| #{i + 1} | #{BUILDS.keys.map { |n| format('%.1f', med.(mandel[n].map { _1[i] })) }.join(' | ')} |" }
  f.puts "| k-nucleotide, s | #{BUILDS.keys.map { |n| format('%.2f', med.(knuc[n])) }.join(' | ')} |"
  f.puts "\nraw:"
  BUILDS.each_key { |n| f.puts "  #{n} knuc #{knuc[n].map { _1.round(2) }.inspect}"; mandel[n].each { f.puts "  #{n} mandel #{_1.inspect}" } }
end
puts File.read("#{OUT}.md")
