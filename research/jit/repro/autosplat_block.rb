# frozen_string_literal: true
# `pairs.each { |k, v| }` yields one Array to a two-parameter block (auto-splat).
# ZJIT: can_direct_invoke_block_iseq rejects argc (1) != lead_num (2), so every call
# goes through the generic rb_vm_invokeblock. YJIT counts it as send_iseq_arity_error.
# ruby --zjit-stats-quiet autosplat_block.rb ; ruby --yjit-stats=quiet autosplat_block.rb
PAIRS = Array.new(10) { |i| ["k#{i}", "v#{i}"] }
def splat_form(pairs) = (acc = 0; pairs.each { |k, v| acc += k.length + v.length }; acc)
def index_form(pairs) = (acc = 0; pairs.each { |kv| acc += kv[0].length + kv[1].length }; acc)
2000.times { splat_form(PAIRS); index_form(PAIRS) }
if defined?(RubyVM::ZJIT) && RubyVM::ZJIT.enabled?
  RubyVM::ZJIT.reset_stats!
  10_000.times { splat_form(PAIRS) }
  s = RubyVM::ZJIT.stats
  puts "splat_form: dynamic_send_count=#{s[:dynamic_send_count]} " + s.select { |k, v| k.to_s.start_with?("send_fallback_") && v.to_i > 0 }.inspect
  RubyVM::ZJIT.reset_stats!
  10_000.times { index_form(PAIRS) }
  s = RubyVM::ZJIT.stats
  puts "index_form: dynamic_send_count=#{s[:dynamic_send_count]} " + s.select { |k, v| k.to_s.start_with?("send_fallback_") && v.to_i > 0 }.inspect
elsif defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled?
  RubyVM::YJIT.reset_stats!
  10_000.times { splat_form(PAIRS) }
  puts "splat_form: send_iseq_arity_error=#{RubyVM::YJIT.runtime_stats[:send_iseq_arity_error]}"
  RubyVM::YJIT.reset_stats!
  10_000.times { index_form(PAIRS) }
  puts "index_form: send_iseq_arity_error=#{RubyVM::YJIT.runtime_stats[:send_iseq_arity_error]}"
end
