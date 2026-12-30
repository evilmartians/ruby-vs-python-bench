# Loaded with RUBYOPT=-r/data/fw/memprobe/probe.rb. Inert until SIGURG (Puma owns SIGPWR as SIGINFO); reads the mode from /data/fw/memprobe/ctl.
module MemProbe
  DIR = "/data/fw/memprobe/out"
  module_function

  def libc
    @libc ||= begin
      r = RbConfig::CONFIG["rubylibprefix"]
      g = Dir["#{r}/gems/*/gems/fiddle-*/lib"].first
      e = Dir["#{r}/gems/*/extensions/*/*/fiddle-*"].first
      $LOAD_PATH.unshift(g, e)
      require "fiddle"
      Fiddle.dlopen(nil)
    end
  end

  def malloc_stats(path)
    sym = libc["malloc_stats"]
    f = Fiddle::Function.new(sym, [], Fiddle::TYPE_VOID)
    save = STDERR.dup
    STDERR.reopen(path, "a")
    f.call
    STDERR.flush
    STDERR.reopen(save)
  rescue Exception => e
    File.write(path, "malloc_stats failed: #{e.class}: #{e.message}\n", mode: "a")
  end

  def malloc_trim
    sym = libc["malloc_trim"]
    Fiddle::Function.new(sym, [Fiddle::TYPE_SIZE_T], Fiddle::TYPE_INT).call(0)
  rescue Exception => e
    "failed #{e.message}"
  end

  def status
    File.read("/proc/self/status").lines.grep(/^(VmRSS|RssAnon|RssFile|RssShmem|VmData|Threads)/).map(&:strip).join(" | ")
  end

  def stats(io)
    require "objspace"
    io.puts "pid #{Process.pid} #{RUBY_DESCRIPTION}"
    io.puts "status_before #{status}"
    io.puts "yjit_enabled #{defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled?}"
    io.puts "threads #{Thread.list.size}"
    io.puts "loaded_features #{$LOADED_FEATURES.size}"
    io.puts "GC.stat #{GC.stat.inspect}"
    GC.stat_heap.each { |k, v| io.puts "GC.stat_heap[#{k}] #{v.inspect}" }
    io.puts "count_objects #{ObjectSpace.count_objects.inspect}"
    io.puts "count_objects_size #{ObjectSpace.count_objects_size.inspect}"
    io.puts "count_imemo_objects #{ObjectSpace.count_imemo_objects.inspect}"
    io.puts "count_tdata_objects_top #{ObjectSpace.count_tdata_objects.sort_by { |_, v| -v }.first(15).inspect}"
    io.puts "memsize_of_all #{ObjectSpace.memsize_of_all}"
    classes = modules = 0; meths = 0; consts = 0
    ObjectSpace.each_object(Module) do |m|
      m.is_a?(Class) ? classes += 1 : modules += 1
      meths += (m.instance_methods(false).size + m.private_instance_methods(false).size + m.singleton_methods(false).size) rescue nil
      consts += (m.constants(false).size rescue 0)
    end
    io.puts "classes #{classes} modules #{modules} methods_defined #{meths} constants #{consts}"
    io.puts "memsize_of_all(Class) #{ObjectSpace.memsize_of_all(Class)} memsize_of_all(Module) #{ObjectSpace.memsize_of_all(Module)} memsize_of_all(String) #{ObjectSpace.memsize_of_all(String)} memsize_of_all(Hash) #{ObjectSpace.memsize_of_all(Hash)} memsize_of_all(Array) #{ObjectSpace.memsize_of_all(Array)}"
    io.puts "RubyVM.stat #{RubyVM.stat.inspect}"
    if defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled?
      s = RubyVM::YJIT.runtime_stats
      keys = %i[inline_code_size outlined_code_size code_region_size freed_code_size yjit_alloc_size compiled_iseq_count compiled_iseq_entry compiled_block_count compiled_branch_count live_iseq_count iseq_alloc_count context_data_bytes live_context_count live_page_count freed_page_count code_gc_count object_shape_count]
      io.puts "YJIT #{s.slice(*keys).inspect}"
      io.puts "YJIT_all_keys #{s.keys.grep(/size|bytes|count_?$|page/).inspect}"
    end
    if defined?(RubyVM::ZJIT) && RubyVM::ZJIT.enabled?
      z = RubyVM::ZJIT.stats
      io.puts "ZJIT #{z.select { |k, _| k.to_s =~ /bytes|compiled|jit_frame|count/ }.inspect}"
    end
    io.puts "zjit_enabled #{defined?(RubyVM::ZJIT) && RubyVM::ZJIT.enabled?}"
    if defined?(Coverage) && Coverage.respond_to?(:running?) && Coverage.running?
      res = Coverage.peek_result
      total = called = 0; files = 0
      res.each_value do |h|
        next unless h.is_a?(Hash) && h[:methods]
        files += 1
        h[:methods].each_value { |n| total += 1; called += 1 if n > 0 }
      end
      io.puts "coverage_methods files=#{files} defined=#{total} called=#{called}"
    end
    begin
      libc
      so = $LOADED_FEATURES.grep(/sqlite3_native\.so/).first
      h = Fiddle.dlopen(so)
      used = Fiddle::Function.new(h["sqlite3_memory_used"], [], Fiddle::TYPE_LONG_LONG).call
      hw = Fiddle::Function.new(h["sqlite3_memory_highwater"], [Fiddle::TYPE_INT], Fiddle::TYPE_LONG_LONG).call(0)
      io.puts "sqlite_memory_used #{used} highwater #{hw} lib #{so}"
    rescue Exception => e
      io.puts "sqlite_memory_used failed #{e.class}: #{e.message}"
    end
    io.puts "status_after #{status}"
  end

  def run
    mode = (File.read("/data/fw/memprobe/ctl").strip rescue "stats")
    tag = mode.split.last
    base = "#{DIR}/ruby-#{Process.pid}-#{tag}"
    case mode
    when /^stats/ then File.open("#{base}.txt", "w") { |io| stats(io) }; malloc_stats("#{base}.malloc")
    when /^jdump/
      sym = libc["mallctl"]
      f = Fiddle::Function.new(sym, [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_SIZE_T], Fiddle::TYPE_INT)
      path = Fiddle::Pointer["#{base}.heap\0"]
      pp = Fiddle::Pointer.malloc(Fiddle::SIZEOF_VOIDP); pp[0, Fiddle::SIZEOF_VOIDP] = [path.to_i].pack("J")
      r = f.call("prof.dump", nil, nil, pp, Fiddle::SIZEOF_VOIDP)
      File.write("#{base}.txt", "prof.dump #{r} #{status}\n")
    when /^malloc/ then malloc_stats("#{base}.malloc")
    when /^dumpall/ then require "objspace"; GC.start; File.open("#{base}.json", "w") { |f| ObjectSpace.dump_all(output: f, full: false) }
    when /^gc/ then GC.start(full_mark: true, immediate_sweep: true); File.write("#{base}.txt", "gc done #{status}\n")
    when /^warmup/ then Process.warmup; File.write("#{base}.txt", "warmup done #{status}\n")
    when /^compact/ then GC.compact; File.write("#{base}.txt", "compact done #{status}\n")
    when /^trim/ then r = malloc_trim; File.write("#{base}.txt", "malloc_trim #{r} #{status}\n")
    end
  rescue Exception => e
    File.write("#{DIR}/ruby-#{Process.pid}-error.txt", "#{e.class}: #{e.message}\n#{e.backtrace&.first(10)&.join("\n")}\n")
  end
end

if ENV["MEMPROBE_NOYJIT"] == "1" && defined?(RubyVM::YJIT)
  class << RubyVM::YJIT
    def enable(**) = false
  end
end
Signal.trap("URG") { Thread.new { MemProbe.run } }
