# frozen_string_literal: true
# replaces: SessionSign#sign
#
# HMAC-SHA256 written out from RFC 2104 over Digest::SHA256, the same
# construction as concurrency/sign_probe.rb. Digest::SHA256 does not link
# OpenSSL: on macOS it calls CommonCrypto, elsewhere Ruby's bundled sha2.c.
# Same output bytes as OpenSSL::HMAC.hexdigest("SHA256", SECRET, data).
#
# Not a fair "idiomatic Ruby" variant: no Ruby developer or library hand-rolls
# HMAC when OpenSSL::HMAC is in the standard library. It is a finding about
# where the time goes. Python counterpart: session_sign_sha2_hmac.py (_sha2,
# HACL*, the same hand-rolled construction).
require_relative "../../../web/ruby/workloads"
require "digest/sha2"

module Workloads
  class SessionSign
    HMAC_KEY = SECRET.b.ljust(64, "\0")
    IPAD = HMAC_KEY.bytes.map { _1 ^ 0x36 }.pack("C*").freeze
    OPAD = HMAC_KEY.bytes.map { _1 ^ 0x5c }.pack("C*").freeze
    raise "HMAC mismatch" unless Digest::SHA256.hexdigest(OPAD + Digest::SHA256.digest(IPAD + "x")) ==
                                 OpenSSL::HMAC.hexdigest("SHA256", SECRET, "x")

    def sign(data) = Digest::SHA256.hexdigest(OPAD + Digest::SHA256.digest(IPAD + data))
  end
end
