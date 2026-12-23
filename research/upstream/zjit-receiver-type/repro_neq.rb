# frozen_string_literal: true
# Same problem through a core method: ZJIT defines BasicObject#!= in Ruby
# (basic_object.rb) so it can inline the `self == other` inside it. That `==`
# site has one profile, shared by every caller of BasicObject#!= in the process.
#
# Usage: ruby --disable-gems --zjit --zjit-stats-quiet repro_neq.rb MODE
#   MODE = skewed  the shared == profile sees Symbols and 1 object with a singleton class
#                  (SkewedMegamorphic: an "other" entry and one type at 75% or more)
#          mega    it sees Symbols and 3 objects with singleton classes (Megamorphic)
#
# test() compares a constant Object, so the receiver of `==` is known statically
# (ObjectExact). With "mega" ZJIT folds the comparison to IsBitEqual; with
# "skewed" it keeps `==` as a dynamic send. --disable-gems keeps RubyGems from
# calling != during boot, so the profile is exactly the one built here.

def singleton_object
  o = Object.new
  def o.tag = nil
  o
end

mode = ARGV.fetch(0, "skewed")
pollute = case mode
          when "skewed" then [:a, :a, singleton_object, :a, :a]
          when "mega"   then [singleton_object, :a, singleton_object, :a, singleton_object]
          else abort "unknown mode #{mode}"
          end

25.times { :a != nil }           # BasicObject#!= calls 1..25: not profiled
pollute.each { |recv| recv != nil } # calls 26..30: profiled, then != compiles

NULL = Object.new
def test(value) = NULL != value

40.times { test(nil) } # the 30th call compiles test, inlining BasicObject#!=
stats = defined?(RubyVM::ZJIT) && RubyVM::ZJIT.stats_enabled?
RubyVM::ZJIT.reset_stats! if stats
n = 0
1_000_000.times { n += 1 if test(nil) }
puts "#{mode}: n=#{n}"
if stats
  s = RubyVM::ZJIT.stats
  %i[dynamic_send_count send_fallback_send_megamorphic side_exit_count].each do |k|
    puts format("  %-34s %12d", k, s[k] || 0)
  end
end
