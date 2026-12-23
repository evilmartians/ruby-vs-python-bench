# Run benchmark-driver N times on a shared machine and report medians.
#
#   ruby bdrun.rb OUT ROUNDS "name::/path/to/ruby args" "name2::..." -- a.yml b.yml
#
# Each round is one benchmark-driver invocation (ips runner, every executable, every file).
# Before each round it waits until the 1-minute load average is under 3 for three checks
# 30 s apart, and records `uptime` (other sessions on this machine run test suites).
# OUT gets the raw per-round values and a Markdown table of medians.
require "open3"

BDLIB = ENV.fetch("BDLIB", "/private/tmp/claude-501/s/910954768560/scratchpad/gems/gems/benchmark_driver-0.17.0")
BD = ["/opt/homebrew/opt/ruby/bin/ruby", "-I", "#{BDLIB}/lib", "#{BDLIB}/exe/benchmark-driver"]
out, rounds, *rest = ARGV
sep = rest.index("--") or abort "need -- before the yml files"
execs = rest[0...sep]
ymls = rest[(sep + 1)..]
rounds = Integer(rounds)
RUN_DURATION = ENV.fetch("RUN_DURATION", "2")

def load1 = `sysctl -n vm.loadavg`.split[1].to_f

def quiet(log)
  n = 0
  while n < 3
    load1 < 3 ? n += 1 : n = 0
    sleep 30
  end
  u = `uptime`.strip
  log.puts "quiet: #{u}"
  log.flush
  u
end

def parse_num(s)
  m = s.strip.match(/\A([\d.]+)([kMGT]?)\z/) or return nil
  m[1].to_f * { "" => 1, "k" => 1e3, "M" => 1e6, "G" => 1e9, "T" => 1e12 }[m[2]]
end

names = execs.map { _1.split("::", 2)[0] }
vals = Hash.new { |h, k| h[k] = Hash.new { |h2, k2| h2[k2] = [] } } # vals[bench][exec] = [...]
uptimes = []
File.open(out + ".log", "a") do |log|
  log.puts "== #{Time.now} #{execs.inspect} #{ymls.inspect} rounds=#{rounds} run_duration=#{RUN_DURATION}"
  rounds.times do |r|
    uptimes << quiet(log)
    ymls.each do |yml|
      cmd = [*BD, yml, *execs.flat_map { ["-e", _1] }, "-o", "markdown", "--run-duration", RUN_DURATION]
      o, e, st = Open3.capture3(*cmd)
      log.puts "-- round #{r + 1} #{yml}\n#{o}#{e}"
      log.flush
      abort "benchmark-driver failed: #{e}\n#{o}" unless st.success?
      o.each_line do |line|
        next unless line.start_with?("|") && !line.start_with?("|:") && !line.start_with?("|   |")
        cells = line.split("|").map(&:strip).reject(&:empty?)
        bench = cells.shift
        nums = cells.map { parse_num(_1) }
        next if nums.empty? || nums.any?(&:nil?) # header row
        nums.each_with_index { |v, i| vals[bench][names[i]] << v }
      end
    end
    log.puts "after round #{r + 1}: #{`uptime`.strip}"
  end
end

system(RbConfig.ruby, File.join(__dir__, "summarize.rb"), out + ".log")
