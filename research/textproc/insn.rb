# In-process instructions-retired counter (macOS proc_pid_rusage, RUSAGE_INFO_V4).
# Deterministic estimate helper, not a timer.
require "fiddle"
module Insn
  LIB = Fiddle.dlopen(nil)
  F = Fiddle::Function.new(LIB["proc_pid_rusage"], [Fiddle::TYPE_INT, Fiddle::TYPE_INT, Fiddle::TYPE_VOIDP], Fiddle::TYPE_INT)
  BUF = Fiddle::Pointer.malloc(512, Fiddle::RUBY_FREE)
  PID = Process.pid
  def self.now
    F.call(PID, 4, BUF)
    BUF[248, 8].unpack1("Q")
  end
  # instructions per call of the block, averaged over n calls, after one warm-up call
  def self.per(n = 30)
    yield
    a = now; n.times { yield }; (now - a) / n
  end
end
