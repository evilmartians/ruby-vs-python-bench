# Compares OpenSSL::HMAC.digest/hexdigest/base64digest (the one-shot path) with
# the instance path, HMAC.new(key, md).update(data).digest, on random inputs,
# and checks that the error classes are unchanged.
# Run: ruby -I openssl-gem/lib -I build/<name> fuzz_oneshot.rb
require "openssl"
srand(1)
digests = %w[MD5 SHA1 SHA224 SHA256 SHA384 SHA512 SHA512-224 SHA512-256 SHA3-224 SHA3-256 SHA3-384 SHA3-512 SM3 BLAKE2b512 BLAKE2s256 RIPEMD160 MD5-SHA1 sha256 2.16.840.1.101.3.4.2.1]
n = 0
digests.each do |name|
  begin
    OpenSSL::Digest.new(name)
  rescue => e
    warn "skip #{name}: #{e.class}"
    next
  end
  [name, OpenSSL::Digest.new(name)].each do |md|
    300.times do
      key = Random.bytes([0, 1, 31, 64, 65, 128, 129, 200, rand(400)].sample)
      data = Random.bytes([0, 1, 55, 56, 64, rand(2000)].sample)
      want = OpenSSL::HMAC.new(key, md).update(data).digest
      got = OpenSSL::HMAC.digest(md, key, data)
      raise "digest mismatch #{name} #{key.bytesize} #{data.bytesize}" unless got == want
      raise "encoding" unless got.encoding == Encoding::BINARY
      raise "hex mismatch" unless OpenSSL::HMAC.hexdigest(md, key, data) == want.unpack1("H*")
      raise "hex encoding #{OpenSSL::HMAC.hexdigest(md, key, data).encoding}" unless OpenSSL::HMAC.hexdigest(md, key, data).encoding == OpenSSL::HMAC.new(key, md).hexdigest.encoding
      raise "b64 mismatch" unless OpenSSL::HMAC.base64digest(md, key, data) == [want].pack("m0")
      n += 1
    end
  end
end
# Non-ASCII and to_str arguments
o = Object.new; def o.to_str = "kéy"
raise "to_str" unless OpenSSL::HMAC.hexdigest("SHA256", o, o) == OpenSSL::HMAC.new("kéy", "SHA256").update("kéy").hexdigest
# data#to_str that modifies the key: the one-shot must see the key as HMAC.new did
%i[digest hexdigest].each do |m|
  k = +"original key"; d = Object.new
  d.define_singleton_method(:to_str) { k.replace("z" * 99); "payload" }
  k2 = +"original key"; d2 = Object.new
  d2.define_singleton_method(:to_str) { k2.replace("z" * 99); "payload" }
  inst = OpenSSL::HMAC.new(k2, "SHA256") << d2
  want = m == :digest ? inst.digest : inst.hexdigest
  raise "mutating to_str #{m}" unless OpenSSL::HMAC.public_send(m, "SHA256", k, d) == want
end
# Error classes
def err = (yield; :none) rescue $!.class
[
  -> { OpenSSL::HMAC.digest("NOPE", "k", "d") },
  -> { OpenSSL::HMAC.digest("SHA256", 1, "d") },
  -> { OpenSSL::HMAC.digest("SHA256", "k", 1) },
  -> { OpenSSL::HMAC.digest("NOPE", 1, 1) },
  -> { OpenSSL::HMAC.digest("NOPE", "k", 1) },
  -> { OpenSSL::HMAC.digest(nil, "k", "d") },
  -> { OpenSSL::HMAC.digest("SHAKE128", "k", "d") },
].each_with_index do |f, i|
  puts "error case #{i}: #{err(&f)}"
end
puts "ok #{n} cases"
