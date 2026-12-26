# frozen_string_literal: true
# HMAC as Rails, Sinatra and Roda call it, timed on whichever openssl gem is first on the load
# path (run.sh passes the patched build or ruby/openssl master with -I). One process prints one
# line per case: nanoseconds per operation, median of 7 samples of about 0.3 s each.
#
# Cases use the frameworks' own code where it can be called directly:
#   rails81-*    ActiveSupport::MessageVerifier from activesupport 8.1.4.1 (one-shot hexdigest)
#   railsmain-*  the same class with generate_digest as on rails/rails main (#59430): key one
#                OpenSSL::HMAC per verifier, sign with a dup of it
#   *-csrf-page  four CSRF tokens on one page (csrf_meta_tags plus three forms, per-form tokens on)
#                under a new session key: 8.1.4.1 calls OpenSSL::HMAC.digest per token; main
#                (#59197) keys once per real token and dups; the code is copied from each version
#   sinatra-*    Rack::Session::Encryptor (rack-session 2.1.1, what `enable :sessions` uses) and
#                Rack::Protection::AuthenticityToken (rack-protection 4.2.2)
#   roda-*       whole requests through Rack::MockRequest: a Roda 3.111 app with the sessions and
#                route_csrf plugins; a Sinatra 4.2.2 app with sessions and an authenticity token
require "openssl"
require "securerandom"

hmac_impl = OpenSSL::HMAC.method(:hexdigest).source_location ? "ruby (master)" : "C one-shot (patched)"
warn "openssl gem #{OpenSSL::VERSION}, #{OpenSSL::OPENSSL_LIBRARY_VERSION}, HMAC.hexdigest: #{hmac_impl}, #{RUBY_DESCRIPTION}"

require "active_support"
require "active_support/message_verifier"
require "rack"
require "rack/mock_request"
require "rack/session"
require "rack/protection"
require "roda"
require "sinatra/base"

class MainVerifier < ActiveSupport::MessageVerifier
  # rails/rails main, activesupport/lib/active_support/message_verifier.rb (after #59430)
  def freeze
    return self if frozen?
    @hmac = nil
    super
  end

  private
    def generate_digest(data)
      if frozen?
        OpenSSL::HMAC.hexdigest(@digest, @secret, data)
      else
        hmac.dup.update(data).hexdigest
      end
    end

    def hmac
      @hmac ||= OpenSSL::HMAC.new(@secret, @digest)
    end
end

SECRET = SecureRandom.random_bytes(64)
MESSAGE = { "user_id" => 1234, "flash" => "Signed in successfully." }.freeze
IDENTIFIERS = ["!real_csrf_token", "/posts#post", "/comments#post", "/session#delete"].freeze

v81 = ActiveSupport::MessageVerifier.new(SECRET, digest: "SHA256")
vmain = MainVerifier.new(SECRET, digest: "SHA256")
signed81 = v81.generate(MESSAGE)
signedmain = vmain.generate(MESSAGE)
raise "signatures differ" unless signed81 == signedmain

# 8.1.4.1, ActionController::RequestForgeryProtection#csrf_token_hmac
def csrf_page_81(key)
  IDENTIFIERS.each { |id| OpenSSL::HMAC.digest(OpenSSL::Digest::SHA256.new, key, id) }
end

# main (#59197): keyed once per real token, copied per identifier
def csrf_page_main(key)
  hmac = OpenSSL::HMAC.new(key, "SHA256")
  IDENTIFIERS.each { |id| hmac.dup.update(id).digest }
end

encryptor = Rack::Session::Encryptor.new(SECRET, purpose: "rack.session")
sealed = encryptor.encrypt(MESSAGE)

class RodaApp < Roda
  plugin :sessions, secret: SECRET
  plugin :route_csrf
  route do |r|
    session["visits"] = (session["visits"] || 0) + 1
    "<form method=post action=/posts>#{csrf_tag("/posts")}</form>"
  end
end

class SinatraApp < Sinatra::Base
  set :environment, :production
  set :sessions, true
  set :session_secret, SECRET
  set :protection, false
  get "/" do
    session["visits"] = (session["visits"] || 0) + 1
    token = Rack::Protection::AuthenticityToken.token(session, path: "/posts", method: :post)
    "<form method=post action=/posts><input name=authenticity_token value=#{token}></form>"
  end
end

def cookie_for(app)
  res = Rack::MockRequest.new(app).get("/")
  raise "no cookie: #{res.status}" unless res["set-cookie"]
  res["set-cookie"].split(";").first
end
roda = RodaApp.freeze.app
roda_cookie = cookie_for(roda)
sinatra = SinatraApp.new
sinatra_cookie = cookie_for(sinatra)
roda_env = -> { Rack::MockRequest.env_for("/", "HTTP_COOKIE" => roda_cookie) }
sinatra_env = -> { Rack::MockRequest.env_for("/", "HTTP_COOKIE" => sinatra_cookie) }
raise "roda request failed" unless roda.call(roda_env.call)[0] == 200
raise "sinatra request failed" unless sinatra.call(sinatra_env.call)[0] == 200

CASES = {
  "rails81-generate" => -> { v81.generate(MESSAGE) },
  "railsmain-generate" => -> { vmain.generate(MESSAGE) },
  "rails81-verify" => -> { v81.verified(signed81) },
  "railsmain-verify" => -> { vmain.verified(signedmain) },
  "rails81-csrf-page" => -> { csrf_page_81(SecureRandom.random_bytes(32)) },
  "railsmain-csrf-page" => -> { csrf_page_main(SecureRandom.random_bytes(32)) },
  "sinatra-session-encrypt" => -> { encryptor.encrypt(MESSAGE) },
  "sinatra-session-decrypt" => -> { encryptor.decrypt(sealed) },
  "sinatra-csrf-token" => -> { Rack::Protection::AuthenticityToken.token({}, path: "/posts", method: :post) },
  "roda-request" => -> { roda.call(roda_env.call) },
  "sinatra-request" => -> { sinatra.call(sinatra_env.call) },
}

def measure(&blk)
  clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) }
  n = 1
  loop do # calibrate to about 0.3 s per sample
    t = clock.call; n.times { blk.call }; el = clock.call - t
    break n = [(n * 3e8 / [el, 1].max).ceil, 1].max if el > 3e7
    n *= 4
  end
  samples = Array.new(7) do
    t = clock.call; n.times { blk.call }; (clock.call - t).fdiv(n)
  end
  samples.sort[3]
end

only = ARGV.empty? ? CASES.keys : ARGV
if ENV["SMOKE"]
  only.each { |name| CASES.fetch(name).call }
  puts "smoke ok: #{only.size} cases"
  exit
end
only.each do |name|
  blk = CASES.fetch(name)
  measure(&blk) # warm-up pass, also lets the JIT compile
  puts format("%-26s %10.0f ns", name, measure(&blk))
  $stdout.flush
end
