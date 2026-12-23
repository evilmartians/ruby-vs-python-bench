# Compares OpenSSL::HMAC.new(...).digest with the one-shot class methods
# under whatever OPENSSL_CONF is set (meant for a FIPS provider configured
# with and without hmac-key-check). Prints one line per case:
#   key_len digest_arg  new=<result>  digest=<result>  hexdigest=<result>  SAME|DIFF
# Run via fips_compare.sh, which picks the bundle and the config.
require "openssl"

so = $LOADED_FEATURES.grep(/openssl\.bundle/).first
puts "bundle: #{so}"
puts "library: #{OpenSSL::OPENSSL_LIBRARY_VERSION}  fips_mode: #{OpenSSL.fips_mode}"
puts "OPENSSL_CONF: #{ENV["OPENSSL_CONF"].inspect}"
if ENV["LOAD_DEFAULT"]
  # The gem has no property-query or library-context API; providers and the
  # fips=yes default property are all it can change, for both paths alike.
  OpenSSL::Provider.load("default")
  OpenSSL.fips_mode = false
  puts "loaded the default provider, fips_mode now #{OpenSSL.fips_mode}"
end

def outcome
  r = yield
  "ok:#{r.unpack1("H*")[0, 16]}"
rescue => e
  "#{e.class}: #{e.message}"
end

data = "The quick brown fox jumps over the lazy dog"
diffs = 0
[0, 1, 8, 13, 14, 16, 20, 32, 64, 65, 200].each do |len|
  key = "k" * len
  [["SHA256", "SHA256"], ["Digest(SHA256)", OpenSSL::Digest.new("SHA256")],
   ["SHA512", "SHA512"], ["SHA3-256", "SHA3-256"], ["MD5", "MD5"], ["KECCAK-256", "KECCAK-256"]].each do |label, md|
    n = outcome { OpenSSL::HMAC.new(key, md).update(data).digest }
    d = outcome { OpenSSL::HMAC.digest(md, key, data) }
    h = outcome { [OpenSSL::HMAC.hexdigest(md, key, data)].pack("H*") }
    b = outcome { OpenSSL::HMAC.base64digest(md, key, data).unpack1("m0") }
    same = (n == d && n == h && n == b)
    # Exception messages may differ in wording; compare classes too.
    cls = ->(s) { s.start_with?("ok:") ? s : s.split(":").first }
    same_cls = [d, h, b].all? { |x| cls[x] == cls[n] }
    diffs += 1 unless same_cls
    puts format("%3d %-15s new=%-60s digest=%-60s hex=%-12s b64=%-12s %s",
                len, label, n, d, h == n ? "(=new)" : h, b == n ? "(=new)" : b,
                same ? "SAME" : (same_cls ? "SAME-CLASS" : "DIFF"))
  end
end
puts "cases with a different outcome class: #{diffs}"
