# frozen_string_literal: true
# Does inlining a yielding Array method make its sends megamorphic under ZJIT?
# ruby --zjit-stats-quiet --zjit-inline-threshold=200 inline_megamorphic.rb
class Array
  def my_each_with_index
    i = 0
    while i < length
      yield self[i], i
      i += 1
    end
    self
  end
end
ROUTES = Array.new(20) { |i| [i.to_s, /\A\/r#{i}\z/] }
def run(paths)
  acc = 0
  paths.each do |path|
    idx = -1
    ROUTES.my_each_with_index do |(_, re), i|
      if re.match?(path)
        idx = i
        break
      end
    end
    acc += idx
  end
  acc
end
paths = Array.new(1000) { |i| "/r#{i % 25}" }
50.times { run(paths) }
RubyVM::ZJIT.reset_stats! if RubyVM::ZJIT.stats_enabled?
r = 0
50.times { r = run(paths) }
p r
s = RubyVM::ZJIT.stats
s.select { |k, v| v.is_a?(Integer) && v > 0 && k.to_s =~ /megamorphic|polymorphic|not_specialized|throw|dynamic_send|inline_block|inline_method|send_count|side_exit_count|opt_send_without_block|exit_/ }.each { |k, v| puts "#{k}: #{v}" }
