# frozen_string_literal: true

# Web-app workloads, standard library only. Each class builds its data in
# initialize (not timed) and returns an integer checksum from #run (timed).
# python/workloads.py mirrors this file step for step; the checksums match.
# Both files are written the way an experienced developer in each language would
# write them; research/idiomatic/ explains every choice (December 23, 2026).

require "json"
require "uri"
require "erb/util"
require "openssl"
require "base64"

module Workloads
  class Rng
    def initialize(seed)
      @s = seed
    end

    def int(n)
      @s = (@s * 1103515245 + 12345) & 0x7fffffff
      @s % n
    end

    def pick(list)
      list[int(list.size)]
    end
  end

  FIRST = %w[Ada Alan Grace Linus Yukihiro Barbara Ken Dennis Margaret Edsger
             Donald Frances Radia Guido Sandi Aaron Eileen Jeremy Kasper Avdi].freeze
  LAST = %w[Lovelace Turing Hopper Torvalds Matsumoto Liskov Thompson Ritchie
            Hamilton Dijkstra Knuth Allen Perlman Rossum Metz Patterson Uchitelle].freeze
  WORDS = %w[ruby rails fast startup ship delight agent queue cache stream server
             deploy query model view controller test spec gem bundle R&D <script>
             "beta" a<b team build scale hire users growth revenue launch].freeze
  STATUSES = %w[paid paid paid pending refunded].freeze
  ROLES = %w[admin member member member guest].freeze
  TAGS = %w[new sale eco gift <hot> limited bundle].freeze

  def self.mix(acc, x)
    (acc * 31 + x) & 0xffffffff
  end

  def self.sentence(rng, n)
    Array.new(n) { rng.pick(WORDS) }.join(" ")
  end

  # 1. Serialize an API payload of orders to JSON, parse it back, total it.
  class JsonApi
    def initialize
      rng = Rng.new(1)
      @orders = Array.new(300) do |i|
        {
          "id" => i,
          "number" => "ORD-#{100000 + i}",
          "status" => rng.pick(STATUSES),
          "customer" => {
            "id" => rng.int(1000),
            "name" => "#{rng.pick(FIRST)} #{rng.pick(LAST)}",
            "email" => "user#{rng.int(100000)}@example.com"
          },
          "items" => Array.new(1 + rng.int(5)) do
            { "sku" => "SKU-#{rng.int(9999)}", "name" => Workloads.sentence(rng, 3),
              "qty" => 1 + rng.int(4), "price_cents" => 100 + rng.int(20000) }
          end,
          "created_at" => "2026-#{1 + rng.int(12)}-#{1 + rng.int(28)}T10:00:00Z",
          "tags" => Array.new(rng.int(3)) { rng.pick(TAGS) }
        }
      end
    end

    def run
      body = JSON.generate(@orders)
      total = JSON.parse(body).sum do |order|
        order["items"].sum { |item| item["qty"] * item["price_cents"] }
      end
      Workloads.mix(body.length, total)
    end
  end

  # 2. Render an HTML product listing with escaping, like a compiled template.
  class HtmlRender
    def initialize
      rng = Rng.new(2)
      @user = "#{rng.pick(FIRST)} #{rng.pick(LAST)}"
      @products = Array.new(200) do |i|
        { id: i, name: Workloads.sentence(rng, 3), description: Workloads.sentence(rng, 25),
          price_cents: 99 + rng.int(50000), stock: rng.int(12),
          tags: Array.new(rng.int(4)) { rng.pick(TAGS) } }
      end
    end

    def h(s) = ERB::Util.html_escape(s)

    def price(cents) = format("%d.%02d", cents / 100, cents % 100)

    def truncate(s, n) = s.length > n ? "#{s[0, n - 3]}..." : s

    def run
      buf = +"<!DOCTYPE html><html><head><title>Products</title></head><body>"
      buf << "<header><p>Signed in as #{h(@user)}</p></header><table>"
      @products.each do |p|
        css = case p[:stock]
              when 0 then "sold-out"
              when ...5 then "low"
              else "ok"
              end
        buf << "<tr class=\"#{css}\"><td><a href=\"/products/#{p[:id]}\">#{h(p[:name])}</a></td>"
        buf << "<td>#{h(truncate(p[:description], 80))}</td><td>$#{price(p[:price_cents])}</td><td>"
        p[:tags].each { |t| buf << "<span class=\"tag\">#{h(t)}</span>" }
        buf << "</td></tr>"
      end
      buf << "</table></body></html>"
      buf.length
    end
  end

  # 3. Match request paths against Rails-style routes and extract params.
  class Router
    RESOURCES = %w[users posts comments orders products invoices teams projects
                   tickets events].freeze

    Route = Data.define(:index, :regexp)

    def initialize
      patterns = RESOURCES.flat_map { |r| ["/#{r}", "/#{r}/new", "/#{r}/:id", "/#{r}/:id/edit"] }
      patterns += ["/users/:user_id/posts/:id", "/teams/:team_id/projects/:project_id/tickets/:id",
                   "/orders/:order_id/invoices/:id/download", "/search/:query/page/:page"]
      @routes = patterns.each_with_index.map do |pat, index|
        source = pat.gsub(/:(\w+)/, '(?<\1>[^/]+)')
        Route.new(index:, regexp: /\A#{source}\z/)
      end
      rng = Rng.new(3)
      @paths = Array.new(1000) do
        pat = patterns[rng.int(patterns.size + 3)] || "/missing/#{rng.int(100)}"
        pat.gsub(/:\w+/) { (1 + rng.int(99999)).to_s }
      end
    end

    def run
      acc = 0
      @paths.each do |path|
        route = @routes.find { |r| r.regexp.match?(path) }
        params = route ? route.regexp.match(path).named_captures : {}
        acc = Workloads.mix(acc, route ? route.index + 1 : 0)
        params.each_value { |v| acc = Workloads.mix(acc, v.length) }
      end
      acc
    end
  end

  # 4. Parse raw HTTP/1.1 requests: request line, headers, query, cookies, form.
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

    def run
      acc = 0
      @requests.each do |raw|
        head, body = raw.split("\r\n\r\n", 2)
        lines = head.split("\r\n")
        _method, target, _version = lines[0].split
        _path, query = target.split("?", 2)
        headers = {}
        lines[1..].each do |line|
          key, value = line.split(":", 2)
          headers[key.strip.downcase] = value.strip
        end
        params = URI.decode_www_form(query)
        cookies = headers["cookie"].split(";").to_h { |c| c.strip.split("=", 2) }
        form = headers["content-type"] == "application/x-www-form-urlencoded" ? URI.decode_www_form(body) : []
        acc = Workloads.mix(acc, headers.size + cookies.size)
        (params + form).each { |k, v| acc = Workloads.mix(acc, k.length + v.length) }
      end
      acc
    end
  end

  # 5. Hydrate model objects from database rows (strings), cast, validate, serialize.
  class OrmHydrate
    class User
      EMAIL = /\A[^@\s]+@[^@\s]+\.[a-z]+\z/i

      attr_reader :id, :email, :name, :age, :balance_cents, :active, :created_at, :role, :errors

      def initialize(row)
        @id = Integer(row[0])
        @email = row[1]
        @name = row[2]
        @age = Integer(row[3])
        @balance_cents = Integer(row[4])
        @active = row[5] == "t"
        @created_at = Time.new(row[6], in: "UTC")
        @role = row[7]
        @errors = {}
      end

      def valid?
        @errors = {}
        (@errors[:email] ||= []) << "is invalid" unless EMAIL.match?(@email)
        (@errors[:name] ||= []) << "is too short" if @name.length < 2
        (@errors[:age] ||= []) << "is out of range" unless (13..120).cover?(@age)
        (@errors[:role] ||= []) << "is not included" unless ROLES.include?(@role)
        @errors.empty?
      end

      def to_h
        { id: @id, email: @email, name: @name, age: @age, balance_cents: @balance_cents,
          active: @active, created_at: @created_at, role: @role }
      end
    end

    def initialize
      rng = Rng.new(5)
      @rows = Array.new(1000) do |i|
        email = rng.int(10) == 0 ? "broken-email" : "user#{i}@example.com"
        [i.to_s, email, rng.int(20) == 0 ? "A" : "#{rng.pick(FIRST)} #{rng.pick(LAST)}",
         (5 + rng.int(100)).to_s, rng.int(1000000).to_s, rng.int(2) == 0 ? "t" : "f",
         format("2026-%02d-%02d %02d:%02d:%02d", 1 + rng.int(12), 1 + rng.int(28),
                rng.int(24), rng.int(60), rng.int(60)),
         rng.int(8) == 0 ? "owner" : rng.pick(ROLES)]
      end
    end

    def run
      acc = 0
      @rows.each do |row|
        user = User.new(row)
        valid = user.valid?
        h = user.to_h
        acc = Workloads.mix(acc, valid ? 1 : 0)
        acc = Workloads.mix(acc, h[:age] + h[:created_at].day + h[:created_at].hour + user.errors.size)
        acc = Workloads.mix(acc, h[:balance_cents] & 0xffff)
      end
      acc
    end
  end

  # 6. Business reporting over a collection: filter, group, sum, sort, top N.
  class ReportAggregate
    def initialize
      rng = Rng.new(6)
      @orders = Array.new(3000) do |i|
        { id: i, customer_id: rng.int(200), status: rng.pick(STATUSES),
          total_cents: 500 + rng.int(100000), month: 1 + rng.int(12), items: 1 + rng.int(6) }
      end
    end

    def run
      paid = @orders.select { |o| o[:status] == "paid" }
      by_customer = Hash.new(0)
      paid.each { |o| by_customer[o[:customer_id]] += o[:total_cents] }
      top = by_customer.sort_by { |id, total| [-total, id] }.first(20)
      monthly = paid.group_by { |o| o[:month] }.transform_values do |os|
        sum = os.sum { |o| o[:total_cents] }
        { count: os.size, sum: sum, avg: sum / os.size, items: os.sum { |o| o[:items] } }
      end
      refund_rate = @orders.count { |o| o[:status] == "refunded" } * 10000 / @orders.size
      acc = refund_rate
      top.each { |id, total| acc = Workloads.mix(acc, id + total) }
      monthly.keys.sort.each do |m|
        r = monthly[m]
        acc = Workloads.mix(acc, r[:count] + r[:sum] + r[:avg] + r[:items])
      end
      acc
    end
  end

  # 7. Content processing: slugs, a Markdown subset to HTML, word counts, excerpts.
  class TextProcessing
    def initialize
      rng = Rng.new(7)
      @posts = Array.new(150) do
        title = "#{Workloads.sentence(rng, 6)} & #{rng.pick(WORDS)}"
        lines = Array.new(12) do
          case rng.int(5)
          when 0 then "# #{Workloads.sentence(rng, 4)}"
          when 1 then "## #{Workloads.sentence(rng, 5)}"
          else
            "#{Workloads.sentence(rng, 8)} **#{rng.pick(WORDS)}** with `#{rng.pick(WORDS)}` " \
              "and [#{rng.pick(WORDS)}](https://example.com/#{rng.int(999)}) #{Workloads.sentence(rng, 6)}"
          end
        end
        { title: title, body: lines.join("\n") }
      end
    end

    def slugify(s) = s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")

    def inline(s)
      s.gsub(/\*\*(.+?)\*\*/, '<strong>\1</strong>')
       .gsub(/`([^`]+)`/, '<code>\1</code>')
       .gsub(/\[([^\]]+)\]\(([^)]+)\)/, '<a href="\2">\1</a>')
    end

    def markdown(text)
      ERB::Util.html_escape(text).split("\n").map do |line|
        if line.start_with?("## ") then "<h2>#{inline(line[3..])}</h2>"
        elsif line.start_with?("# ") then "<h1>#{inline(line[2..])}</h1>"
        else "<p>#{inline(line)}</p>"
        end
      end.join("\n")
    end

    def excerpt(html, n)
      text = html.gsub(/<[^>]+>/, "")
      return text if text.length <= n
      cut = text[0, n]
      "#{cut[0, cut.rindex(" ") || n]}..."
    end

    def run
      acc = 0
      @posts.each do |post|
        html = markdown(post[:body])
        acc = Workloads.mix(acc, slugify(post[:title]).length)
        acc = Workloads.mix(acc, html.length + post[:body].split.size)
        acc = Workloads.mix(acc, excerpt(html, 140).length)
      end
      acc
    end
  end

  # 8. Signed session cookies: JSON, base64url, HMAC-SHA256, constant-time verify.
  class SessionSign
    SECRET = "s3cr3t-key-base-for-the-benchmark-0123456789abcdef"

    def initialize
      rng = Rng.new(8)
      @sessions = Array.new(500) do
        { "user_id" => rng.int(100000), "csrf" => format("%08x%08x", rng.int(1 << 30), rng.int(1 << 30)),
          "flash" => Workloads.sentence(rng, 5), "expires_at" => 1_800_000_000 + rng.int(86400) }
      end
    end

    def sign(data) = OpenSSL::HMAC.hexdigest("SHA256", SECRET, data)

    def secure_compare(a, b) = a.bytesize == b.bytesize && OpenSSL.fixed_length_secure_compare(a, b)

    def run
      acc = 0
      @sessions.each do |session|
        data = Base64.urlsafe_encode64(JSON.generate(session), padding: false)
        cookie = "#{data}--#{sign(data)}"
        value, _, digest = cookie.rpartition("--")
        raise "bad signature" unless secure_compare(digest, sign(value))

        decoded = JSON.parse(Base64.urlsafe_decode64(value))
        acc = Workloads.mix(acc, decoded["user_id"] + cookie.length)
      end
      acc
    end
  end

  ALL = %w[JsonApi HtmlRender Router RequestParse OrmHydrate ReportAggregate
           TextProcessing SessionSign].freeze
end
