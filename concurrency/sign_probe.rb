# frozen_string_literal: true
# Is SessionSign's in-process scaling limit OpenSSL? Usage:
#   ruby sign_probe.rb MODE VARIANT WORKERS PER    (MODE: ractors | processes)
# VARIANT: full (SessionSign as benchmarked, OpenSSL::HMAC), full-digest (same, with an
# HMAC built on Digest::SHA256, which doesn't link OpenSSL), hmac-openssl and hmac-digest
# (only the two HMACs per session, no JSON or Base64).
require_relative "../web/ruby/workloads"
require "digest/sha2"
Warning[:experimental] = false

module DigestHMAC
  KEY = Workloads::SessionSign::SECRET.b.ljust(64, "\0")
  IPAD = KEY.bytes.map { _1 ^ 0x36 }.pack("C*").freeze
  OPAD = KEY.bytes.map { _1 ^ 0x5c }.pack("C*").freeze
  def self.hexdigest(data) = Digest::SHA256.hexdigest(OPAD + Digest::SHA256.digest(IPAD + data))
end
raise "HMAC mismatch" unless DigestHMAC.hexdigest("x") == OpenSSL::HMAC.hexdigest("SHA256", Workloads::SessionSign::SECRET, "x")

class DigestSign < Workloads::SessionSign
  def sign(data) = DigestHMAC.hexdigest(data)
end

def work(variant, per)
  case variant
  when "full" then b = Workloads::SessionSign.new; per.times { b.run }
  when "full-digest" then b = DigestSign.new; per.times { b.run }
  when "hmac-openssl", "hmac-digest"
    datas = Array.new(500) { |i| "eyJ1c2VyX2lkIjo#{i}xMjM0NSwiY3NyZiI6ImFiY2RlZiJ9" }
    secret = Workloads::SessionSign::SECRET
    per.times do
      datas.each do |d|
        2.times { variant == "hmac-openssl" ? OpenSSL::HMAC.hexdigest("SHA256", secret, d) : DigestHMAC.hexdigest(d) }
      end
    end
  else abort "unknown variant"
  end
end

mode, variant, workers, per = ARGV[0], ARGV[1], Integer(ARGV[2]), Integer(ARGV[3])
t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
case mode
when "ractors" then Array.new(workers) { Ractor.new(variant, per) { |v, k| work(v, k); :ok } }.each(&:value)
when "processes" then Array.new(workers) { fork { work(variant, per) } }.each { Process.wait(_1) }
else abort "unknown mode"
end
wall = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0
puts format("rps=%.1f", workers * per / wall)
