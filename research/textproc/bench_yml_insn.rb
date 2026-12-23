# Instructions per iteration of each benchmark in a benchmark-driver YAML file. Deterministic estimate.
require "yaml"
require_relative "insn"
y = YAML.load_file(ARGV[0])
eval(y["prelude"], TOPLEVEL_BINDING)
y["benchmark"].each do |name, code|
  next if ARGV[1] && name !~ Regexp.new(ARGV[1])
  f = eval("-> { #{code} }", TOPLEVEL_BINDING)
  printf "%-36s %10d\n", name, Insn.per(200, &f)
end
