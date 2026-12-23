# frozen_string_literal: true
# HMAC-SHA256 signatures per second across workers of one process (Ractors) or forked processes.
#
#   ruby -I LIB -I BUILD hmac_concurrency.rb MODE WORKERS SECONDS [METHOD]
#
# MODE: ractors | processes. METHOD: hexdigest (default) | new (HMAC.new.update.hexdigest).
# Each worker builds its own 1,024 keys (16 to 64 bytes) and messages (100 to 200 bytes)
# from a seed of its own, then signs the next pair in a loop. All workers start at the same
# CLOCK_MONOTONIC instant (shared across forks) and stop at the same one, so the total is
# the sum of counts over SECONDS. Prints one line: sigs_per_s=... per_worker=...
require "openssl"
Warning[:experimental] = false

mode, workers, secs, meth = ARGV[0], Integer(ARGV[1]), Float(ARGV[2]), ARGV[3] || "hexdigest"
now = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
start = now.() + 0.5 + 0.05 * workers
stop = start + secs

def work(wid, start, stop, meth)
  rng = Random.new(1000 + wid)
  keys = Array.new(1024) { rng.bytes(16 + rng.rand(49)) }
  msgs = Array.new(1024) { rng.bytes(100 + rng.rand(101)) }
  t = Process.clock_gettime(Process::CLOCK_MONOTONIC) while (t || 0) < start
  n = 0
  i = 0
  loop do
    256.times do
      i = (i + 1) & 1023
      if meth == "new"
        OpenSSL::HMAC.new(keys[i], "SHA256").update(msgs[i]).hexdigest
      else
        OpenSSL::HMAC.hexdigest("SHA256", keys[i], msgs[i])
      end
    end
    n += 256
    break if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= stop
  end
  late = Process.clock_gettime(Process::CLOCK_MONOTONIC) - stop
  [n, late]
end

results =
  case mode
  when "ractors"
    Array.new(workers) { |w| Ractor.new(w, start, stop, meth) { |*a| work(*a) } }.map(&:value)
  when "processes"
    Array.new(workers) do |w|
      r, wr = IO.pipe
      pid = fork do
        r.close
        wr.write(Marshal.dump(work(w, start, stop, meth)))
        wr.close
        exit!(0)
      end
      wr.close
      [pid, r]
    end.map { |pid, r| v = Marshal.load(r.read); r.close; Process.wait(pid); v }
  else abort "unknown mode"
  end

late = results.map(&:last).max
abort "a worker started late" if now.() > stop + 5
counts = results.map(&:first)
puts format("sigs_per_s=%.0f per_worker=%s max_overrun_ms=%.1f", counts.sum / secs, counts.map { (_1 / secs).round }.join(","), late * 1000)
