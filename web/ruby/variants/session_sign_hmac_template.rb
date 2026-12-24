# frozen_string_literal: true
# replaces: SessionSign
#
# Key the HMAC once and copy it per signature: OpenSSL::HMAC.new(SECRET, "SHA256")
# at setup, then hmac.dup.update(data).hexdigest. The copy carries the keyed
# state, so each signature skips what OpenSSL::HMAC.hexdigest repeats on every
# call in the openssl gem: looking up the digest, building an EVP_PKEY from the
# key, and EVP_DigestSignInit. The output is the same HMAC-SHA256.
#
# Python's counterpart is hmac.new(SECRET, digestmod=hashlib.sha256) once, then
# .copy() per signature (research/python_counterparts/session_sign_hmac_copy.py);
# measure both, since the workloads.py version creates a new HMAC per call.
require_relative "../workloads"

module Workloads
  remove_const(:SessionSign) if const_defined?(:SessionSign, false)

  class SessionSign
    SECRET = "s3cr3t-key-base-for-the-benchmark-0123456789abcdef"

    def initialize
      rng = Rng.new(8)
      @sessions = Array.new(500) do
        { "user_id" => rng.int(100000), "csrf" => format("%08x%08x", rng.int(1 << 30), rng.int(1 << 30)),
          "flash" => Workloads.sentence(rng, 5), "expires_at" => 1_800_000_000 + rng.int(86400) }
      end
      @hmac = OpenSSL::HMAC.new(SECRET, "SHA256")
    end

    def sign(data) = @hmac.dup.update(data).hexdigest

    def run
      acc = 0
      @sessions.each do |session|
        data = Base64.urlsafe_encode64(JSON.generate(session), padding: false)
        cookie = "#{data}--#{sign(data)}"
        value, _, digest = cookie.rpartition("--")
        expected = sign(value)
        raise "bad signature" unless digest.bytesize == expected.bytesize && OpenSSL.fixed_length_secure_compare(digest, expected)
        decoded = JSON.parse(Base64.urlsafe_decode64(value))
        acc = Workloads.mix(acc, decoded["user_id"] + cookie.length)
      end
      acc
    end
  end
end
