# frozen_string_literal: true
# replaces: RequestParse
#
# As request_parse_cgi.rb, made to match parse_qsl(keep_blank_values=True) exactly:
# empty pairs ("a=1&&b=2", a leading or trailing "&") are skipped, and invalid
# UTF-8 after unescaping becomes U+FFFD, as unquote(errors="replace") does.
#
# Decode the query string and the form body the way Python's parse_qsl does:
# split on "&", partition each pair on "=", then unescape "+" and %XX in key and
# value. CGI.unescape (the C extension cgi/escape, which Ruby 4 still ships after
# moving the rest of cgi out of the default gems) does the unescaping.
#
# URI.decode_www_form returns the same pairs here, but does more per call than
# parse_qsl: an ascii_only? scan of the whole string, a binary copy, a gsub! per
# key and value even when there is no escape, and force_encoding plus scrub! on
# every key and value. Python's unquote returns the string as is when it holds
# no "%". The rest of the parse is unchanged.
require "cgi/escape"
require_relative "../workloads"

module Workloads
  remove_const(:RequestParse) if const_defined?(:RequestParse, false)

  class RequestParse
    def initialize
      rng = Rng.new(4)
      @requests = Array.new(300) do
        name = "#{rng.pick(FIRST)}+#{rng.pick(LAST)}"
        body = "name=#{name}&email=user#{rng.int(9999)}%40example.com&tags=#{rng.pick(TAGS)}&tags=#{rng.pick(TAGS)}&note=#{rng.pick(WORDS)}%20%26%20more"
        "POST /search?q=#{rng.pick(WORDS)}+#{rng.pick(WORDS)}&page=#{rng.int(50)}&sort=desc HTTP/1.1\r\n" \
          "Host: sfruby.com\r\nUser-Agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0)\r\n" \
          "Accept: text/html,application/xhtml+xml\r\nAccept-Language: en-US,en;q=0.9\r\n" \
          "Cookie: session=#{rng.int(1 << 30)}; theme=dark; locale=en\r\n" \
          "Content-Type: application/x-www-form-urlencoded\r\nContent-Length: #{body.length}\r\n\r\n#{body}"
      end
    end

    # unquote(errors="replace"): a valid string comes back as is.
    def utf8(s) = s.valid_encoding? ? s : s.scrub

    # parse_qsl(qs, keep_blank_values=True)
    def decode_form(str)
      str.split("&").filter_map do |pair|
        next if pair.empty?
        key, _, value = pair.partition("=")
        [utf8(CGI.unescape(key)), utf8(CGI.unescape(value))]
      end
    end

    def run
      acc = 0
      @requests.each do |raw|
        head, body = raw.split("\r\n\r\n", 2)
        lines = head.split("\r\n")
        _method, target, _version = lines[0].split(" ")
        _path, query = target.split("?", 2)
        headers = {}
        lines[1..].each do |line|
          key, value = line.split(":", 2)
          headers[key.strip.downcase] = value.strip
        end
        params = decode_form(query)
        cookies = headers["cookie"].split(";").to_h { |c| c.strip.split("=", 2) }
        form = headers["content-type"] == "application/x-www-form-urlencoded" ? decode_form(body) : []
        acc = Workloads.mix(acc, headers.size + cookies.size)
        (params + form).each { |k, v| acc = Workloads.mix(acc, k.length + v.length) }
      end
      acc
    end
  end
end
