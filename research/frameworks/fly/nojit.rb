# Loaded with RUBYOPT=-r (fw.sh -nojit): keep Rails from turning YJIT on (config.yjit in load_defaults 7.2+).
module RubyVM::YJIT
  def self.enable(**) = false
end if defined?(RubyVM::YJIT)
