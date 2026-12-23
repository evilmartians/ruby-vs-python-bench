# steering only, not a measurement. usage: ruby ab.rb NAME INNER ROUNDS [--zjit] variant...
#   '-' = Ruby baseline, 'py' = Python baseline (PYTHON_JIT=0), 'py:FILE' = Python counterpart
ROOT = "/Users/irinanazarova/Projects/ruby-vs-python-bench"
R = "#{ROOT}/opt/ruby-master/bin/ruby"; PY = "#{ROOT}/opt/python-main/bin/python3"
H = "#{ROOT}/web/ruby/harness.rb"; PH = "#{ROOT}/web/python/harness.py"
name, inner, rounds = ARGV[0], ARGV[1], ARGV[2].to_i
flags = ARGV[3..].grep(/\A--/); flags = ["--yjit"] if flags.empty?
vs = ARGV[3..].grep_v(/\A--/)
best = Hash.new(Float::INFINITY)
rounds.times do
  vs.shuffle.each do |v|
    cmd = case v
          when "-" then [R, *flags, H]
          when "py" then [PY, PH]
          when /\Apy:(.*)/ then [PY, File.expand_path($1)]
          else [R, *flags, "-r", File.expand_path(v), H]
          end
    out = IO.popen({ "PYTHON_JIT" => "0" }, ["nice", "-n", "10", *cmd, name, "8", inner], &:read)
    t = out.scan(/runtime: (\d+)/).flatten.map(&:to_i).last(4).min
    abort "bad output #{v}: #{out[-300..]}" unless t && out[/checksum=(\d+)/, 1]
    best[v] = [best[v], t].min
  end
end
base = best["-"]
vs.each { |v| printf("%-44s %8dus %s\n", File.basename(v), best[v], base.finite? ? format("%.2fx", best[v].to_f / base) : "") }
