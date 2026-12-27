at_exit do
  st = File.read("/proc/self/status")
  g = ->(k) { st[/^#{k}:\s+(\d+)/, 1].to_i / 1024.0 }
  exe = File.readlink("/proc/self/exe")
  bin = 0
  File.read("/proc/self/smaps").split(/^(?=\h+-\h+ )/).each { |m| bin += m[/^Rss:\s+(\d+)/, 1].to_i if m.lines.first.include?(exe) }
  $stderr.puts "MEMPROBE hwm=%.1f rss=%.1f anon=%.1f file=%.1f binary=%.1f" % [g["VmHWM"], g["VmRSS"], g["RssAnon"], g["RssFile"], bin / 1024.0]
end
