# Run benchmark-driver N times on a shared machine and report medians.
#
#   ruby bdrun.rb OUT ROUNDS "name::/path/to/ruby args" "name2::..." -- a.yml b.yml
#
# Each round is one benchmark-driver invocation (ips runner, every executable, every file).
# Before each round it waits until the 1-minute load average is under 3 for three checks
# QUIET_SLEEP s apart (default 30), and records `uptime` (other sessions on this machine run test suites).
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
QUIET_SLEEP = Integer(ENV.fetch("QUIET_SLEEP", "30"))

def load1 = `sysctl -n vm.loadavg`.split[1].to_f

def quiet(log)
  # A round doesn't start while $PAUSE_FILE exists (used to build or test between rounds).
  sleep 5 while ENV["PAUSE_FILE"] && File.exist?(ENV["PAUSE_FILE"])
  # QUIET_LOAD (default 3) is the threshold; after QUIET_MAX_WAIT seconds without three quiet
  # checks it becomes QUIET_FALLBACK_LOAD, and the uptime line says so.
  limit = Float(ENV.fetch("QUIET_LOAD", "3"))
  t0 = Time.now
  n = 0
  while n < 3
    if ENV["QUIET_MAX_WAIT"] && Time.now - t0 > Integer(ENV["QUIET_MAX_WAIT"]) && limit < Float(ENV.fetch("QUIET_FALLBACK_LOAD", "5"))
      limit = Float(ENV.fetch("QUIET_FALLBACK_LOAD", "5"))
      n = 0
    end
    load1 < limit ? n += 1 : n = 0
    sleep QUIET_SLEEP
  end
  u = `uptime`.strip
  log.puts "quiet (< #{limit}): #{u}"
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
