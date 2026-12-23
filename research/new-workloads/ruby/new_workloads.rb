# frozen_string_literal: true

# Draft web workloads, proposed for the web suite (research/landscape.md explains the
# choice). Same contract as web/ruby/workloads.rb: data built in initialize (not timed),
# #run (timed) returns an integer checksum that must equal the Python port's
# (../python/new_workloads.py). Standard library only.
#
# This file reopens the Workloads module from web/ruby/workloads.rb to reuse Rng, mix,
# sentence and the word lists; it does not change anything defined there.

require_relative "../../../web/ruby/workloads"
require "json"
require "erb/util"
require "csv"

module Workloads
  def self.money(cents) = "$#{cents / 100}.#{(cents % 100).to_s.rjust(2, "0")}"

  PLANS = %w[free pro pro team enterprise].freeze
  CATEGORIES = %w[books apparel games kitchen garden].freeze
  STATES = %w[CA CA CA NY TX WA OR].freeze

  # 9. API serializers: model objects to nested hashes (ActiveModel::Serializers /
  # Blueprinter style), with computed and conditional fields, then one JSON document.
  class Serializer
    class Customer
      attr_reader :id, :first_name, :last_name, :email, :plan

      def initialize(id, first_name, last_name, email, plan)
        @id = id
        @first_name = first_name
        @last_name = last_name
        @email = email
        @plan = plan
      end

      def name = "#{@first_name} #{@last_name}"
    end

    class LineItem
      attr_reader :sku, :name, :qty, :unit_cents

      def initialize(sku, name, qty, unit_cents)
        @sku = sku
        @name = name
        @qty = qty
        @unit_cents = unit_cents
      end

      def subtotal_cents = @qty * @unit_cents
    end

    class Order
      attr_reader :id, :number, :status, :customer, :items, :tags, :created_on, :coupon

      def initialize(id, number, status, customer, items, tags, created_on, coupon)
        @id = id
        @number = number
        @status = status
        @customer = customer
        @items = items
        @tags = tags
        @created_on = created_on
        @coupon = coupon
      end

      def total_cents = @items.sum(&:subtotal_cents)

      def paid? = @status == "paid"
    end

    class CustomerSerializer
      def initialize(customer) = @customer = customer

      def as_json
        c = @customer
        { "id" => c.id, "name" => c.name, "email" => c.email, "plan" => c.plan,
          "avatar_url" => "https://cdn.example.com/avatars/#{c.id}.png" }
      end
    end

    class LineItemSerializer
      def initialize(item) = @item = item

      def as_json
        i = @item
        { "sku" => i.sku, "name" => i.name, "qty" => i.qty,
          "unit_price" => Workloads.money(i.unit_cents), "subtotal_cents" => i.subtotal_cents }
      end
    end

    class OrderSerializer
      def initialize(order) = @order = order

      def as_json
        o = @order
        total = o.total_cents
        h = {
          "id" => o.id, "number" => o.number, "status" => o.status,
          "total_cents" => total, "total" => Workloads.money(total), "created_on" => o.created_on,
          "customer" => CustomerSerializer.new(o.customer).as_json,
          "items" => o.items.map { |i| LineItemSerializer.new(i).as_json },
          "tags" => o.tags,
          "links" => { "self" => "/orders/#{o.id}", "customer" => "/customers/#{o.customer.id}" }
        }
        h["coupon"] = o.coupon if o.coupon
        h["receipt_url"] = "/orders/#{o.id}/receipt" if o.paid?
        h
      end
    end

    def initialize
      rng = Rng.new(9)
      customers = Array.new(80) do |i|
        Customer.new(i, rng.pick(FIRST), rng.pick(LAST), "user#{i}@example.com", rng.pick(PLANS))
      end
      @orders = Array.new(250) do |i|
        items = Array.new(1 + rng.int(6)) do
          LineItem.new("SKU-#{rng.int(9999)}", Workloads.sentence(rng, 3), 1 + rng.int(4), 99 + rng.int(20000))
        end
        Order.new(i, "ORD-#{200000 + i}", rng.pick(STATUSES), rng.pick(customers), items,
                  Array.new(rng.int(3)) { rng.pick(TAGS) },
                  format("2026-%02d-%02d", 1 + rng.int(12), 1 + rng.int(28)),
                  rng.int(4) == 0 ? "SAVE#{rng.int(50)}" : nil)
      end
    end

    def run
      data = @orders.map { |o| OrderSerializer.new(o).as_json }
      body = JSON.generate({ "data" => data, "meta" => { "count" => data.size, "page" => 1 } })
      Workloads.mix(body.length, data.sum { |h| h["total_cents"] } & 0xffffff)
    end
  end

  # 10. SQL generation from a chainable, immutable query object (ActiveRecord relation /
  # SQLAlchemy Core style): every request builds a scope, its SQL and bind list, and a count.
  class QueryBuilder
    class Query
      def initialize(table, wheres = [], orders = [], limit_value = nil, offset_value = nil)
        @table = table
        @wheres = wheres
        @orders = orders
        @limit_value = limit_value
        @offset_value = offset_value
      end

      def where(**conds)
        Query.new(@table, @wheres + conds.to_a, @orders, @limit_value, @offset_value)
      end

      def order(**cols)
        Query.new(@table, @wheres, @orders + cols.to_a, @limit_value, @offset_value)
      end

      def limit(n) = Query.new(@table, @wheres, @orders, n, @offset_value)

      def offset(n) = Query.new(@table, @wheres, @orders, @limit_value, n)

      def to_sql = build("*", true)

      def count_sql = build("COUNT(*)", false)

      private

      def quote(name) = "\"#{name}\""

      def build(select, paginate)
        binds = []
        sql = +"SELECT #{select} FROM #{quote(@table)}"
        unless @wheres.empty?
          conditions = @wheres.map do |col, val|
            case val
            when nil then "#{quote(col)} IS NULL"
            when Array
              placeholders = val.map { |v| binds << v; "$#{binds.size}" }
              "#{quote(col)} IN (#{placeholders.join(", ")})"
            else
              binds << val
              "#{quote(col)} = $#{binds.size}"
            end
          end
          sql << " WHERE " << conditions.join(" AND ")
        end
        if paginate
          sql << " ORDER BY " << @orders.map { |col, dir| "#{quote(col)} #{dir.upcase}" }.join(", ") unless @orders.empty?
          sql << " LIMIT #{@limit_value}" if @limit_value
          sql << " OFFSET #{@offset_value}" if @offset_value
        end
        [sql, binds]
      end
    end

    def initialize
      rng = Rng.new(10)
      @requests = Array.new(1500) do
        { account_id: 1 + rng.int(500),
          status: rng.int(3) == 0 ? nil : rng.pick(STATUSES),
          tags: Array.new(rng.int(4)) { rng.pick(TAGS) },
          customer_id: rng.int(5) == 0 ? 1 + rng.int(9999) : nil,
          page: rng.int(20) }
      end
    end

    def run
      acc = 0
      base = Query.new("orders")
      @requests.each do |req|
        scope = base.where(account_id: req[:account_id], deleted_at: nil)
        scope = scope.where(status: req[:status]) if req[:status]
        scope = scope.where(tag: req[:tags]) unless req[:tags].empty?
        scope = scope.where(customer_id: req[:customer_id]) if req[:customer_id]
        [scope.order(created_at: :desc, id: :desc).limit(25).offset(req[:page] * 25).to_sql,
         scope.count_sql].each do |sql, binds|
          acc = Workloads.mix(acc, sql.length + binds.size)
          binds.each { |b| acc = Workloads.mix(acc, b.is_a?(Integer) ? b : b.length) }
        end
      end
      acc
    end
  end

  # 11. Authorization policies (Pundit / CanCanCan style): per check, find the record's
  # policy class, build it, and call the action's predicate.
  class Policy
    class Account
      attr_reader :id, :role, :team_ids

      def initialize(id, role, team_ids)
        @id = id
        @role = role
        @team_ids = team_ids
      end
    end

    Post = Struct.new(:id, :author_id, :team_id, :published, :archived)
    Comment = Struct.new(:id, :author_id, :post_author_id, :locked)
    Project = Struct.new(:id, :owner_id, :team_id, :visibility)
    Invoice = Struct.new(:id, :team_id, :status, :amount_cents)

    class ApplicationPolicy
      attr_reader :user, :record

      def initialize(user, record)
        @user = user
        @record = record
      end

      def index? = false
      def show? = false
      def create? = false
      def update? = false
      def destroy? = false

      private

      def admin? = user.role == "admin"
      def guest? = user.role == "guest"
      def member_of?(team_id) = user.team_ids.include?(team_id)
    end

    class PostPolicy < ApplicationPolicy
      def index? = true
      def show? = record.published || author? || admin?
      def create? = !guest?
      def update? = !record.archived && (author? || admin?)
      def destroy? = admin? || (author? && !record.published)

      private

      def author? = record.author_id == user.id
    end

    class CommentPolicy < ApplicationPolicy
      def index? = true
      def show? = true
      def create? = !guest? && !record.locked
      def update? = record.author_id == user.id && !record.locked
      def destroy? = admin? || record.author_id == user.id || record.post_author_id == user.id
    end

    class ProjectPolicy < ApplicationPolicy
      def index? = !guest?

      def show?
        case record.visibility
        when "public" then true
        when "team" then member_of?(record.team_id) || admin?
        else record.owner_id == user.id || admin?
        end
      end

      def create? = !guest?
      def update? = record.owner_id == user.id || (member_of?(record.team_id) && user.role == "member") || admin?
      def destroy? = record.owner_id == user.id || admin?
    end

    class InvoicePolicy < ApplicationPolicy
      def index? = member_of?(record.team_id) || admin?
      def show? = index?
      def create? = admin?
      def update? = admin? && record.status != "paid"
      def destroy? = admin? && record.status == "pending"
    end

    POLICIES = { Post => PostPolicy, Comment => CommentPolicy, Project => ProjectPolicy,
                 Invoice => InvoicePolicy }.freeze
    ACTIONS = %i[index? show? create? update? destroy?].freeze
    VISIBILITY = %w[public team team private].freeze

    def initialize
      rng = Rng.new(11)
      users = Array.new(60) do |i|
        Account.new(i, rng.pick(ROLES), Set.new(Array.new(rng.int(4)) { rng.int(12) }))
      end
      records = Array.new(400) do |i|
        case rng.int(4)
        when 0 then Post.new(i, rng.int(60), rng.int(12), rng.int(3) != 0, rng.int(6) == 0)
        when 1 then Comment.new(i, rng.int(60), rng.int(60), rng.int(8) == 0)
        when 2 then Project.new(i, rng.int(60), rng.int(12), rng.pick(VISIBILITY))
        else Invoice.new(i, rng.int(12), rng.pick(STATUSES), 1000 + rng.int(100000))
        end
      end
      @checks = Array.new(8000) { [rng.pick(users), rng.pick(records), rng.pick(ACTIONS)] }
    end

    def run
      acc = 0
      @checks.each do |user, record, action|
        allowed = POLICIES[record.class].new(user, record).public_send(action)
        acc = Workloads.mix(acc, allowed ? 1 : 2)
      end
      acc
    end
  end

  # 12. Checkout pricing: cart subtotal, polymorphic promotion rules, shipping, sales tax,
  # in integer cents, producing a receipt with its adjustment lines.
  class Checkout
    Item = Struct.new(:sku, :category, :unit_cents, :qty)
    Cart = Struct.new(:items, :coupon, :state, :member)
    Adjustment = Struct.new(:label, :cents)

    class CategoryPercent
      def initialize(category, bps)
        @category = category
        @bps = bps
      end

      def apply(cart, _subtotal)
        cents = cart.items.sum { |i| i.category == @category ? i.unit_cents * i.qty * @bps / 10000 : 0 }
        Adjustment.new("#{@bps / 100}% off #{@category}", cents) if cents > 0
      end
    end

    class BuyXGetY
      def initialize(category, x, y)
        @category = category
        @x = x
        @y = y
      end

      def apply(cart, _subtotal)
        cents = 0
        cart.items.each do |i|
          next unless i.category == @category
          cents += i.qty / (@x + @y) * @y * i.unit_cents
        end
        Adjustment.new("Buy #{@x} get #{@y} #{@category}", cents) if cents > 0
      end
    end

    class Coupon
      def initialize(code, cents, min_subtotal)
        @code = code
        @cents = cents
        @min_subtotal = min_subtotal
      end

      def apply(cart, subtotal)
        Adjustment.new("Coupon #{@code}", @cents) if cart.coupon == @code && subtotal >= @min_subtotal
      end
    end

    class MemberPercent
      def initialize(bps) = @bps = bps

      def apply(cart, subtotal)
        Adjustment.new("Member #{@bps / 100}%", subtotal * @bps / 10000) if cart.member
      end
    end

    RULES = [CategoryPercent.new("books", 1500), CategoryPercent.new("garden", 1000),
             BuyXGetY.new("games", 2, 1), Coupon.new("WELCOME10", 1000, 5000),
             Coupon.new("BIGSPENDER", 2500, 20000), MemberPercent.new(500)].freeze
    TAX_BPS = { "CA" => 725, "NY" => 400, "TX" => 625, "WA" => 650, "OR" => 0 }.freeze
    COUPONS = [nil, nil, "WELCOME10", "BIGSPENDER", "EXPIRED"].freeze

    Receipt = Struct.new(:subtotal, :adjustments, :discount, :shipping, :tax, :total)

    def self.price(cart)
      subtotal = cart.items.sum { |i| i.unit_cents * i.qty }
      adjustments = RULES.filter_map { |rule| rule.apply(cart, subtotal) }
      discount = [adjustments.sum(&:cents), subtotal].min
      taxable = subtotal - discount
      count = cart.items.sum(&:qty)
      shipping = taxable >= 50000 ? 0 : 599 + (count > 3 ? (count - 3) * 150 : 0)
      tax = (taxable * TAX_BPS[cart.state] + 5000) / 10000
      Receipt.new(subtotal, adjustments, discount, shipping, tax, taxable + shipping + tax)
    end

    def initialize
      rng = Rng.new(12)
      @carts = Array.new(1200) do
        items = Array.new(1 + rng.int(7)) do
          Item.new("SKU-#{rng.int(9999)}", rng.pick(CATEGORIES), 199 + rng.int(9000), 1 + rng.int(5))
        end
        Cart.new(items, rng.pick(COUPONS), rng.pick(STATES), rng.int(3) == 0)
      end
    end

    def run
      acc = 0
      @carts.each do |cart|
        r = Checkout.price(cart)
        acc = Workloads.mix(acc, r.total)
        acc = Workloads.mix(acc, r.discount + r.shipping + r.tax)
        r.adjustments.each { |a| acc = Workloads.mix(acc, a.label.length + a.cents) }
      end
      acc
    end
  end

  # 13. A page rendered from a tree of view components (ViewComponent / Phlex style): each
  # request builds component objects and each writes its own markup into one buffer.
  class ComponentRender
    module Html
      def h(s) = ERB::Util.html_escape(s)

      def open_tag(buf, name, attrs)
        buf << "<" << name
        attrs.each { |k, v| buf << " #{k}=\"#{h(v)}\"" }
        buf << ">"
      end

      def close_tag(buf, name) = buf << "</" << name << ">"
    end

    class Badge
      include Html

      def initialize(label) = @label = label

      def call(buf)
        open_tag(buf, "span", { class: "badge badge-#{@label.length % 3}" })
        buf << h(@label)
        close_tag(buf, "span")
      end
    end

    class Button
      include Html

      def initialize(label, href, variant)
        @label = label
        @href = href
        @variant = variant
      end

      def call(buf)
        open_tag(buf, "a", { class: "btn btn-#{@variant}", href: @href, role: "button" })
        buf << h(@label)
        close_tag(buf, "a")
      end
    end

    class Card
      include Html

      def initialize(product)
        @product = product
        @badges = product[:tags].map { |t| Badge.new(t) }
        @button = if product[:stock] == 0
                    Button.new("Notify me", "/products/#{product[:id]}/notify", "secondary")
                  else
                    Button.new("Add to cart", "/cart?add=#{product[:id]}", "primary")
                  end
      end

      def call(buf)
        p = @product
        open_tag(buf, "article", { class: p[:stock] < 5 ? "card card-low" : "card", id: "product-#{p[:id]}" })
        open_tag(buf, "h3", {})
        buf << h(p[:name])
        close_tag(buf, "h3")
        open_tag(buf, "p", { class: "price" })
        buf << Workloads.money(p[:price_cents])
        close_tag(buf, "p")
        @badges.each { |b| b.call(buf) }
        @button.call(buf)
        close_tag(buf, "article")
      end
    end

    class NavBar
      include Html

      def initialize(user, links)
        @user = user
        @links = links
      end

      def call(buf)
        open_tag(buf, "nav", { class: "nav" })
        @links.each do |label, href|
          open_tag(buf, "a", { href: href })
          buf << h(label)
          close_tag(buf, "a")
        end
        open_tag(buf, "span", { class: "user" })
        buf << h(@user)
        close_tag(buf, "span")
        close_tag(buf, "nav")
      end
    end

    class Pagination
      include Html

      def initialize(page, pages)
        @page = page
        @pages = pages
      end

      def call(buf)
        open_tag(buf, "ul", { class: "pagination" })
        (1..@pages).each do |n|
          open_tag(buf, "li", { class: n == @page ? "active" : "page" })
          open_tag(buf, "a", { href: "?page=#{n}" })
          buf << n.to_s
          close_tag(buf, "a")
          close_tag(buf, "li")
        end
        close_tag(buf, "ul")
      end
    end

    class Page
      include Html

      def initialize(title, children)
        @title = title
        @children = children
      end

      def call(buf)
        buf << "<!DOCTYPE html><html><head><title>" << h(@title) << "</title></head><body>"
        @children.each { |c| c.call(buf) }
        buf << "</body></html>"
      end
    end

    LINKS = [["Home", "/"], ["Shop", "/products"], ["R&D", "/lab"], ["Cart", "/cart"]].freeze

    def initialize
      rng = Rng.new(13)
      @user = "#{rng.pick(FIRST)} #{rng.pick(LAST)}"
      @products = Array.new(240) do |i|
        { id: i, name: Workloads.sentence(rng, 3), price_cents: 99 + rng.int(50000), stock: rng.int(12),
          tags: Array.new(rng.int(4)) { rng.pick(TAGS) } }
      end
    end

    def run
      acc = 0
      @products.each_slice(40).with_index(1) do |slice, page|
        tree = Page.new("Products, page #{page}",
                        [NavBar.new(@user, LINKS), *slice.map { |p| Card.new(p) }, Pagination.new(page, 6)])
        buf = +""
        tree.call(buf)
        acc = Workloads.mix(acc, buf.length)
      end
      acc
    end
  end

  # 14. A form submission: permit parameters, coerce types, run validations, collect
  # error messages (strong parameters plus ActiveModel::Validations).
  class FormValidate
    PERMITTED = %w[name email age plan newsletter password password_confirmation website].freeze
    TRUE_VALUES = %w[1 true on yes].freeze
    FORM_PLANS = %w[free pro team].freeze
    EMAIL = /\A[^@\s]+@[^@\s]+\.[a-z]+\z/i

    class Signup
      attr_reader :name, :email, :age, :plan, :newsletter, :password, :password_confirmation,
                  :website, :errors

      def initialize(params)
        @name = params["name"].to_s.strip
        @email = params["email"].to_s.strip.downcase
        @age = Integer(params["age"].to_s, exception: false)
        @plan = params.fetch("plan", "free")
        @newsletter = TRUE_VALUES.include?(params["newsletter"])
        @password = params["password"].to_s
        @password_confirmation = params["password_confirmation"].to_s
        @website = params["website"]
        @errors = {}
      end

      def add(attr, message) = (@errors[attr] ||= []) << message

      def valid?
        @errors = {}
        if @name.empty? then add(:name, "can't be blank")
        elsif @name.length < 2 || @name.length > 50 then add(:name, "is the wrong length")
        end
        add(:email, "is invalid") unless EMAIL.match?(@email)
        if @age.nil? then add(:age, "is not a number")
        elsif @age < 13 || @age > 120 then add(:age, "must be between 13 and 120")
        end
        add(:plan, "is not included in the list") unless FORM_PLANS.include?(@plan)
        add(:password, "is too short (minimum is 8 characters)") if @password.length < 8
        add(:password_confirmation, "doesn't match Password") if @password != @password_confirmation
        add(:website, "must start with https://") if @website && !@website.empty? && !@website.start_with?("https://")
        @errors.empty?
      end

      def full_messages
        @errors.flat_map do |attr, messages|
          label = attr.name.tr("_", " ").capitalize
          messages.map { |m| "#{label} #{m}" }
        end
      end
    end

    def initialize
      rng = Rng.new(14)
      @submissions = Array.new(1500) do |i|
        password = rng.int(6) == 0 ? "short" : "pw-#{rng.int(1 << 30)}-secret"
        user = {
          "name" => rng.int(25) == 0 ? " " : "#{rng.pick(FIRST)} #{rng.pick(LAST)}",
          "email" => rng.int(10) == 0 ? "not-an-email" : "User#{i}@Example.com ",
          "age" => rng.int(20) == 0 ? "abc" : (8 + rng.int(110)).to_s,
          "plan" => rng.pick(PLANS),
          "newsletter" => rng.pick(%w[1 0 true false on]),
          "password" => password,
          "password_confirmation" => rng.int(8) == 0 ? "typo" : password,
          "admin" => "true",
          "role" => "owner"
        }
        user["website"] = rng.int(2) == 0 ? "https://example.com/#{i}" : "example.com" if rng.int(3) == 0
        user.delete("plan") if rng.int(9) == 0
        { "user" => user, "commit" => "Sign up", "authenticity_token" => "tok#{i}" }
      end
    end

    def run
      acc = 0
      @submissions.each do |params|
        permitted = params["user"].slice(*PERMITTED)
        form = Signup.new(permitted)
        valid = form.valid?
        acc = Workloads.mix(acc, valid ? 1 : 0)
        acc = Workloads.mix(acc, permitted.size + (form.age || 0) + (form.newsletter ? 7 : 3))
        form.full_messages.each { |m| acc = Workloads.mix(acc, m.length) }
      end
      acc
    end
  end

  # 15. CSV import (expected to favour Python, whose csv module is C while Ruby's csv gem
  # is Ruby): parse rows with headers, cast, tally per plan.
  class CsvImport
    def initialize
      rng = Rng.new(15)
      lines = ["id,name,email,plan,amount_cents,signed_up,notes"]
      2000.times do |i|
        note = case rng.int(4)
               when 0 then ""
               when 1 then Workloads.sentence(rng, 4)
               when 2 then "#{Workloads.sentence(rng, 3)}, #{rng.pick(WORDS)}"
               else "said \"#{rng.pick(WORDS)}\" twice"
               end
        note = "\"#{note.gsub('"', '""')}\"" if note.include?('"') || note.include?(",")
        lines <<"#{i},#{rng.pick(FIRST)} #{rng.pick(LAST)},user#{i}@example.com,#{rng.pick(PLANS)}," \
                 "#{rng.int(100000)},2026-#{format("%02d", 1 + rng.int(12))}-#{format("%02d", 1 + rng.int(28))},#{note}"
      end
      @text = "#{lines.join("\n")}\n"
    end

    def run
      acc = 0
      revenue = Hash.new(0)
      CSV.parse(@text, headers: true).each do |row|
        amount = Integer(row["amount_cents"])
        revenue[row["plan"]] += amount
        acc = Workloads.mix(acc, row["name"].length + row["notes"].to_s.length + row["signed_up"][5, 2].to_i)
      end
      revenue.keys.sort.each { |plan| acc = Workloads.mix(acc, revenue[plan] & 0xffffff) }
      acc
    end
  end

  # 16. Router's routes and paths, matched with a segment tree instead of one regex per
  # route (the design of Rails' Journey, Roda, hanami-router and Litestar; Router mirrors
  # Django and Starlette). Static segments win over parameters, with backtracking, which
  # picks the same route as Router's first-match order here, so the checksum equals Router's.
  class TreeRouter
    class Node
      attr_reader :static
      attr_accessor :param, :route

      def initialize
        @static = {}
        @param = nil
        @route = nil
      end
    end

    def initialize
      patterns = []
      Router::RESOURCES.each do |r|
        patterns << "/#{r}" << "/#{r}/new" << "/#{r}/:id" << "/#{r}/:id/edit"
      end
      patterns << "/users/:user_id/posts/:id" << "/teams/:team_id/projects/:project_id/tickets/:id"
      patterns << "/orders/:order_id/invoices/:id/download" << "/search/:query/page/:page"
      @root = Node.new
      patterns.each_with_index do |pat, i|
        node = @root
        names = []
        pat.split("/").drop(1).each do |seg|
          if seg.start_with?(":")
            names << seg[1..]
            node = (node.param ||= Node.new)
          else
            node = (node.static[seg] ||= Node.new)
          end
        end
        node.route ||= [i, names]
      end
      rng = Rng.new(3)
      @paths = Array.new(1000) do
        pat = patterns[rng.int(patterns.size + 3)] || "/missing/#{rng.int(100)}"
        pat.gsub(/:\w+/) { (1 + rng.int(99999)).to_s }
      end
    end

    def match(node, segs, i, values)
      return node.route if i == segs.size
      seg = segs[i]
      if (child = node.static[seg]) && (route = match(child, segs, i + 1, values))
        return route
      end
      if (child = node.param)
        values << seg
        route = match(child, segs, i + 1, values)
        return route if route
        values.pop
      end
      nil
    end

    def run
      acc = 0
      @paths.each do |path|
        values = []
        index, names = match(@root, path.split("/").drop(1), 0, values)
        params = index ? names.zip(values).to_h : {}
        acc = Workloads.mix(acc, (index || -1) + 1)
        params.each_value { |v| acc = Workloads.mix(acc, v.length) }
      end
      acc
    end
  end

  # 17. Webhook ingestion (expected to favour Python: two regex substitutions per key):
  # parse a camelCase JSON payload, convert every key to snake_case the way
  # ActiveSupport's underscore and Python's inflection.underscore do, then read it.
  class WebhookIngest
    CAMEL_ACRONYM = /([A-Z\d]+)([A-Z][a-z])/
    CAMEL = /([a-z\d])([A-Z])/

    def self.underscore(word) = word.gsub(CAMEL_ACRONYM, '\\1_\\2').gsub(CAMEL, '\\1_\\2').downcase

    def self.deep_snake(obj)
      case obj
      when Hash then obj.to_h { |k, v| [underscore(k), deep_snake(v)] }
      when Array then obj.map { |v| deep_snake(v) }
      else obj
      end
    end

    EVENTS = %w[order.paid order.refunded customer.updated invoice.finalized].freeze

    def initialize
      rng = Rng.new(17)
      @bodies = Array.new(300) do |i|
        JSON.generate({
          "eventId" => "evt_#{rng.int(1 << 30)}", "eventType" => rng.pick(EVENTS), "apiVersion" => "2026-11-01",
          "createdAt" => 1_800_000_000 + rng.int(86400), "livemode" => rng.int(2) == 0,
          "data" => {
            "orderId" => "ord_#{i}", "customerEmail" => "user#{rng.int(9999)}@example.com",
            "lineItems" => Array.new(1 + rng.int(5)) do
              { "productId" => "prod_#{rng.int(999)}", "SKUCode" => "SKU-#{rng.int(9999)}",
                "unitPriceCents" => 100 + rng.int(20000), "quantity" => 1 + rng.int(4), "taxBehavior" => "exclusive" }
            end,
            "shippingAddress" => { "line1" => "#{rng.int(999)} Market St", "postalCode" => (94100 + rng.int(60)).to_s,
                                   "countryCode" => "US", "isPOBox" => false },
            "metadata" => { "utmSource" => rng.pick(WORDS), "abTestVariant" => "B#{rng.int(4)}" }
          }
        })
      end
    end

    def run
      acc = 0
      @bodies.each do |body|
        event = WebhookIngest.deep_snake(JSON.parse(body))
        data = event["data"]
        total = data["line_items"].sum { |li| li["unit_price_cents"] * li["quantity"] }
        acc = Workloads.mix(acc, total & 0xffff)
        acc = Workloads.mix(acc, data["shipping_address"]["postal_code"].length + event["event_type"].length)
        data.each_key { |k| acc = Workloads.mix(acc, k.length) }
        data["shipping_address"].each_key { |k| acc = Workloads.mix(acc, k.length) }
      end
      acc
    end
  end

  NEW = %w[Serializer QueryBuilder Policy Checkout ComponentRender FormValidate CsvImport TreeRouter
           WebhookIngest].freeze
end
