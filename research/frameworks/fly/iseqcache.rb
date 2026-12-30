# A minimal compile cache through Ruby's load_iseq hook, used in place of Bootsnap's for the lazy-ISeq experiment.
# Bootsnap's compile cache makes Rails fail to boot on a Ruby built with -DUSE_LAZY_LOAD=1, so these runs set
# DISABLE_BOOTSNAP=1. Bootsnap 1.27 still installs its load_iseq hook when the gem loads (compile_cache.rb calls
# ISeq.install!(nil) at the top level), which would shadow this one, so that install is made a no-op here.
module ISeqCache
  DIR = ENV.fetch("ISEQ_CACHE")
  Dir.mkdir(DIR) unless Dir.exist?(DIR)

  def load_iseq(path)
    f = File.join(DIR, path.tr("/", "%"))
    return load_from_binary(File.binread(f), path, path) if File.exist?(f)
    File.binwrite(f, compile_file(path).to_binary)
    nil
  rescue SyntaxError, RuntimeError
    nil
  end
end
RubyVM::InstructionSequence.singleton_class.prepend(ISeqCache)

module Bootsnap; module CompileCache; module ISeq; end; end; end
Bootsnap::CompileCache::ISeq.singleton_class.prepend(Module.new { def install!(*) = nil })
