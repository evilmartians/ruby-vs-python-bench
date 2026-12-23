def t(l) = (t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC); r = yield; printf("%-26s %7.3f s\n", l, Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0); r)
s = ("ACGT" * 31_770_840).b; len = s.bytesize
a = t("bytesplice wrap") { out = "\n".b * (len + (len + 59) / 60); src = 0; dst = 0; while src < len; n = len - src < 60 ? len - src : 60; out.bytesplice(dst, n, s, src, n); src += 60; dst += 61; end; out }
b = t("IO::Buffer copy") { ib = IO::Buffer.for(s); ob = IO::Buffer.new(len + (len + 59) / 60); ob.clear(10); src = 0; dst = 0; while src < len; n = len - src < 60 ? len - src : 60; ob.copy(ib, dst, n, src); src += 60; dst += 61; end; ob.get_string }
c = t("scan.join") { s.scan(/.{1,60}/m).join("\n") << "\n" }
d = t("gsub .{60}") { s.gsub(/.{60}/m, "\\0\n").tap { |x| x << "\n" unless x.end_with?("\n") } }
raise "b" unless a == b
raise "c" unless a == c
raise "d" unless a == d
