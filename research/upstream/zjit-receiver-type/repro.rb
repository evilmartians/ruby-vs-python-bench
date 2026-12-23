# frozen_string_literal: true
# ZJIT: an inlined callee's shared profile hides a receiver class the caller knows.
#
# Usage: ruby --zjit --zjit-stats-quiet repro.rb MODE
#   MODE = skewed  len() sees 4 Arrays and 1 object with a singleton class (SkewedMegamorphic)
#          mega    len() sees 2 Arrays and 3 objects with singleton classes (Megamorphic)
#          clean   len() sees only Arrays (Monomorphic)
#
# In every mode hot() gets the same Array and calls a.empty? first, so ZJIT
# guards the parameter as ArrayExact, then inlines len() into hot(): the class
# of x in `x.length` is known statically. resolve_receiver_type uses that class for
# Megamorphic and Polymorphic profiles but not for SkewedMegamorphic ones, so
# only "skewed" keeps `x.length` as a dynamic send ("send_megamorphic").
# Default flags (call threshold 30, 5 profiles per instruction, inline threshold 30).

def len(x) = x.length

def hot(a, n)
  return 0 if a.empty? # monomorphic profile: guards a as ArrayExact
  s = 0
  i = 0
  while i < n
    s += len(a)
    i += 1
  end
  s
end

def singleton_string
  s = +"abc"
  def s.tag = nil # a singleton class: the profiler counts it as "other"
  s
end

mode = ARGV.fetch(0, "skewed")
pollute = case mode
          when "skewed" then [[1]] * 4 + [singleton_string]
          when "mega"   then [[1]] * 2 + Array.new(3) { singleton_string }
          when "clean"  then [[1]] * 5
          else abort "unknown mode #{mode}"
          end

# Calls 1..25 run in the interpreter without profiling (profile threshold = 30 - 5).
25.times { len([1, 2]) }
# Calls 26..30 are profiled; the 30th call compiles len.
pollute.each { |x| len(x) }

arr = [1, 2, 3]
40.times { hot(arr, 10) } # the 30th call compiles hot, inlining len
stats = defined?(RubyVM::ZJIT) && RubyVM::ZJIT.stats_enabled?
RubyVM::ZJIT.reset_stats! if stats
total = 0
200.times { total += hot(arr, 5_000) } # 1,000,000 calls of len
puts "#{mode}: total=#{total}"
if stats
  s = RubyVM::ZJIT.stats
  keys = %i[dynamic_send_count send_fallback_send_megamorphic send_fallback_send_polymorphic
            side_exit_count inline_cfunc_optimized_send_count]
  keys.each { |k| puts format("  %-34s %12d", k, s[k] || 0) }
end
