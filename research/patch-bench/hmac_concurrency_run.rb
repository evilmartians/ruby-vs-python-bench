# Run hmac_concurrency.rb ROUNDS times for every executable, mode and worker count; report medians.
#
#   ruby hmac_concurrency_run.rb OUT ROUNDS SECONDS METHOD "name::/path/ruby -I.. -I.." ...
#
# Before each round it waits until the 1-minute load average is under 3 for three checks
# QUIET_SLEEP seconds apart (default 20) and records `uptime`, as bdrun.rb does.
require "open3"

out, rounds, secs, meth, *execs = ARGV
rounds = Integer(rounds)
SLEEP = Integer(ENV.fetch("QUIET_SLEEP", "20"))
MODES = %w[ractors processes]
WORKERS = [1, 4, 8]
SCRIPT = File.join(__dir__, "hmac_concurrency.rb")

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
    sleep SLEEP
  end
  u = `uptime`.strip
  log.puts "quiet (< #{limit}): #{u}"
  log.flush
  u
end

vals = Hash.new { |h, k| h[k] = [] }
names = execs.map { _1.split("::", 2)[0] }
File.open(out + ".log", "a") do |log|
  log.puts "== #{Time.now} #{execs.inspect} rounds=#{rounds} seconds=#{secs} method=#{meth}"
  uptimes = []
  rounds.times do |r|
    uptimes << quiet(log)
    MODES.each do |mode|
      WORKERS.each do |w|
        execs.each do |e|
          name, cmd = e.split("::", 2)
          o, er, st = Open3.capture3(*cmd.split, SCRIPT, mode, w.to_s, secs, meth)
          abort "failed: #{cmd} #{mode} #{w}: #{er}#{o}" unless st.success?
          v = o[/sigs_per_s=(\d+)/, 1].to_f
          vals[[mode, w, name]] << v
          log.puts "round #{r + 1} #{mode} #{w} #{name}: #{o.strip}"
          log.flush
        end
      end
    end
    log.puts "after round #{r + 1}: #{`uptime`.strip}"
  end

  med = ->(a) { s = a.sort; s.size.odd? ? s[s.size / 2] : (s[s.size / 2 - 1] + s[s.size / 2]) / 2.0 }
  k = ->(v) { format("%.0fk", v / 1e3) }
  md = +"# #{File.basename(out)}\n\nexecutables: #{execs.join(' ; ')}\n"
  md << "#{rounds} rounds of #{secs} s per configuration, method #{meth}; medians of signatures/s\nuptime before each round:\n"
  uptimes.each { md << "  #{_1}\n" }
  md << "\n| mode | workers | #{names.map { "#{_1} sigs/s" }.join(' | ')} | #{names[1]}/#{names[0]} | #{names.map { "#{_1} scaling vs 1" }.join(' | ')} |\n"
  md << "|---|---:|#{(['---:'] * (names.size * 2 + 1)).join('|')}|\n"
  MODES.each do |mode|
    WORKERS.each do |w|
      m = names.map { med.(vals[[mode, w, _1]]) }
      sc = names.map { |n| format("%.2fx", med.(vals[[mode, w, n]]) / med.(vals[[mode, 1, n]])) }
      md << "| #{mode} | #{w} | #{m.map(&k).join(' | ')} | #{format('%.2fx', m[1] / m[0])} | #{sc.join(' | ')} |\n"
    end
  end
  md << "\nraw signatures/s per round:\n"
  vals.each { |(mode, w, n), a| md << "  #{mode} #{w} #{n}: #{a.map(&k).join(' ')}\n" }
  File.write(out, md)
  puts md
end
