require "openssl"
K = "s3cr3t-key-base-for-the-benchmark-0123456789abcdef"; D = "eyJ1c2VyX2lkIjo0MjQyLCJjc3JmIjoiMDAwMDAwMDAwMDAwMDAwMCIsImZsYXNoIjoicnVieSByYWlscyBmYXN0In0"
tmpl = OpenSSL::HMAC.new(K, "SHA256"); reuse = OpenSSL::HMAC.new(K, "SHA256"); md = OpenSSL::Digest.new("SHA256")
mdobj = OpenSSL::Digest::SHA256.new
ref = OpenSSL::HMAC.hexdigest("SHA256", K, D)
def t(l, n = 20000) = (t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC); n.times { yield }; printf("%-28s %6.2f us\n", l, (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1e6 / n))
2.times do
t("HMAC.hexdigest('SHA256')") { OpenSSL::HMAC.hexdigest("SHA256", K, D) }
t("HMAC.hexdigest(Digest obj)") { OpenSSL::HMAC.hexdigest(md, K, D) }
t("tmpl.dup.update.hexdigest") { tmpl.dup.update(D).hexdigest }
t("reuse.reset.update") { reuse.reset; reuse.update(D); reuse.hexdigest }
t("HMAC.new(K, md)<<D") { (OpenSSL::HMAC.new(K, md) << D).hexdigest }
end
raise unless tmpl.dup.update(D).hexdigest == ref && (reuse.reset; reuse.update(D); reuse.hexdigest) == ref
