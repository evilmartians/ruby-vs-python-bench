# Counting harness for ruby-bench: runs the benchmark block once untraced
# (warm-up, so boot and first-render work is excluded), then once more with a
# TracePoint on the C methods we care about, and prints the call sites.
require File.expand_path("lib/harness", ENV.fetch("RUBY_BENCH_DIR"))

WATCH = {
  Array => %i[<=> count sum],
  String => %i[gsub gsub! sub sub!],
}.freeze

def __rb_kind(v)
  case v
  when Integer then v.is_a?(Integer) && (v.bit_length < 62) ? "Fixnum" : "Bignum"
  when Float then "Float"
  when String then v.instance_of?(String) ? "String" : "String-subclass"
  when Array then "Array"
  else v.class.name || "anon"
  end
end

def run_benchmark(_hint, **)
  yield # warm-up iteration, untraced
  counts = Hash.new(0)
  shapes = Hash.new(0)
  tp = TracePoint.new(:c_call) do |t|
    mids = WATCH[t.defined_class]
    next unless mids && mids.include?(t.method_id)
    loc = caller_locations(1, 1).first
    site = "#{t.defined_class}##{t.method_id} #{loc&.path}:#{loc&.lineno}"
    counts[site] += 1
    if t.method_id == :<=>
      shapes["#{site} [#{t.self.map { |e| __rb_kind(e) }.join(',')}]"] += 1
    end
  end
  tp.enable { yield }
  out = ENV.fetch("COUNT_OUT")
  File.open(out, "w") do |f|
    f.puts "# one traced iteration after one warm-up"
    totals = Hash.new(0)
    counts.each { |k, v| totals[k.split(" ").first] += v }
    totals.sort.each { |k, v| f.puts "TOTAL #{k} #{v}" }
    counts.sort_by { |k, v| [-v, k] }.first(60).each { |k, v| f.puts "#{v}\t#{k}" }
    f.puts "# Array#<=> receiver element kinds"
    shapes.sort_by { |k, v| [-v, k] }.first(30).each { |k, v| f.puts "#{v}\t#{k}" }
  end
end
