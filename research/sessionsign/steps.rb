# Usage: ruby steps.rb STEP 1 N  (harness-shaped args so count.sh can drive it)
# Runs one step of SessionSign N times over the workload's 500 sessions, with
# every input prepared beforehand, so instruction counts can be split by step.
require_relative "../../web/ruby/workloads"
step, _, n = ARGV[0], ARGV[1], Integer(ARGV[2])
W = Workloads::SessionSign
sessions = W.new.instance_variable_get(:@sessions)
key = W::SECRET
jsons = sessions.map { JSON.generate(_1) }
datas = jsons.map { Base64.urlsafe_encode64(_1, padding: false) }
sigs = datas.map { OpenSSL::HMAC.hexdigest("SHA256", key, _1) }
cookies = datas.zip(sigs).map { |d, s| "#{d}--#{s}" }
decoded = datas.map { Base64.urlsafe_decode64(_1) }
hmac = OpenSSL::HMAC.new(key, "SHA256")
require "digest"
module DigestHMAC # RFC 2104 over Digest::SHA256, as concurrency/sign_probe.rb
  B = 64
  def self.keyed(key)
    key = Digest::SHA256.digest(key) if key.bytesize > B
    key = key.ljust(B, "\0")
    [Digest::SHA256.new.update(key.unpack("C*").map { _1 ^ 0x36 }.pack("C*")),
     Digest::SHA256.new.update(key.unpack("C*").map { _1 ^ 0x5c }.pack("C*"))]
  end
  I, O = keyed(W::SECRET)
  def self.hexdigest(data) = O.dup.update(I.dup.update(data).digest).hexdigest
end
acc = 0
body = case step
  when "loop" then -> i { acc += i }
  when "json_generate" then -> i { JSON.generate(sessions[i]) }
  when "b64_encode" then -> i { Base64.urlsafe_encode64(jsons[i], padding: false) }
  when "hmac_hexdigest" then -> i { OpenSSL::HMAC.hexdigest("SHA256", key, datas[i]) }
  when "hmac_new" then -> i { OpenSSL::HMAC.new(key, "SHA256") }
  when "hmac_dup" then -> i { hmac.dup.update(datas[i]).hexdigest }
  when "digest_hmac" then -> i { DigestHMAC.hexdigest(datas[i]) }
  when "interpolate" then -> i { "#{datas[i]}--#{sigs[i]}" }
  when "split" then -> i { cookies[i].split("--", 2) }
  when "compare" then -> i { s = sigs[i]; s.bytesize == s.bytesize && OpenSSL.fixed_length_secure_compare(s, sigs[i]) }
  when "b64_decode" then -> i { Base64.urlsafe_decode64(datas[i]) }
  when "json_parse" then -> i { JSON.parse(decoded[i]) }
  when "mix" then -> i { acc = Workloads.mix(acc, 77 + cookies[i].length) }
  else abort "unknown step #{step}"
end
n.times { 500.times(&body) }
