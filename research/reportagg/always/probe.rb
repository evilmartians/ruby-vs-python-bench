# Reflection and tracing of Array#count and #sum: run in the interpreter, --yjit and --zjit.
%i[count sum].each do |name|
  m = [].method(name)
  puts "#{name}: parameters=#{m.parameters.inspect} arity=#{m.arity} owner=#{m.owner} source_location=#{m.source_location.inspect}"
end
def calls(a) = [a.count, a.count(1), a.count { |x| x }, a.sum, a.sum(0), a.sum { |x| x }]
200.times { calls([1, 2]) }
events = []
tp = TracePoint.new(:call, :c_call, :return, :c_return) { |t| events << "#{t.event}:#{t.method_id}" if %i[count sum].include?(t.method_id) }
tp.enable { calls([1, 2]) }
puts "trace: #{events.join(' ')}"
line = __LINE__ + 1
loc = nil; [1].count { loc = caller_locations(1, 1).first }
puts "caller inside count block: #{loc.label} #{loc.path == __FILE__ ? 'this file' : loc.path}:#{loc.lineno == line ? 'call line' : loc.lineno}"
begin
  [1].sum { raise "x" }
rescue => e
  puts "backtrace: #{e.backtrace_locations.first(2).map { |l| "#{l.label}@#{l.path == __FILE__ ? 'file' : l.path}:#{l.lineno}" }.join(' | ')}"
end
$stderr = STDOUT
$VERBOSE = true
print "warning: "; [1, 2].count(1) {}
