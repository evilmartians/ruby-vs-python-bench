def t(l) = (t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC); r = yield; printf("%-26s %7.3f s\n", l, Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0); r)
bin = ARGV[0] == "bin"
io = File.open("/Users/irinanazarova/Projects/ruby-vs-python-bench/benchmarksgame/input/fasta25000000.txt")
io.binmode if bin
segs = t("each_line('>')") { io.each_line(">").to_a }
seg = segs.max_by(&:bytesize)
puts "segment #{seg.bytesize} bytes, #{seg.encoding}"
header, _, s = seg.partition("\n")
t("delete!") { s.delete!("\n\r >") }
t("reverse!") { s.reverse! }
t("tr!") { s.tr!("wsatugcyrkmbdhvnATUGCYRKMBDHVN", "WSTAACGRYMKVHDBNTAACGRYMKVHDBN") }
len = s.bytesize
t("slice+<< (ruby-4)") { r = String.new(capacity: len + len / 60 + 10); i = 0; while i < len; r << s[i, 60]; r << "\n"; i += 60; end; r }
t("bytesplice wrap") { out = "\n".b * (len + (len + 59) / 60); src = 0; dst = 0; while src < len; n = len - src < 60 ? len - src : 60; out.bytesplice(dst, n, s, src, n); src += 60; dst += 61; end; out }
t("byteslice+<<") { r = String.new(capacity: len + len / 60 + 10); i = 0; while i < len; r << s.byteslice(i, 60) << "\n"; i += 60; end; r }
