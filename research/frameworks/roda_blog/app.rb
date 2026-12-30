# frozen_string_literal: true
require_relative 'models'

require 'roda'

require 'tilt'
require 'tilt/erubi'

class RodaBlog < Roda
  opts[:check_dynamic_arity] = false
  opts[:check_arity] = :warn

  plugin :default_headers,
    'Content-Type'=>'text/html',
    'X-Frame-Options'=>'deny',
    'X-Content-Type-Options'=>'nosniff'

  plugin :content_security_policy do |csp|
    csp.default_src :none
    csp.style_src :self
    csp.form_action :self
    csp.script_src :self
    csp.connect_src :self
    csp.base_uri :none
    csp.frame_ancestors :none
  end

  plugin :render_coverage if defined?(SimpleCov)

  plugin :route_csrf
  plugin :render, escape: true, layout: './layout', :assume_fixed_locals=>true, :template_opts=>{chain_appends: !defined?(SimpleCov), freeze: true, skip_compiled_encoding_detection: true, scope_class: self, default_fixed_locals: '()', extract_fixed_locals: true}
  plugin :render_each
  plugin :public
  plugin :h
  plugin :json
  plugin :status_303
  plugin :Integer_matcher_max
  plugin :typecast_params_sized_integers, :sizes=>[64], :default_size=>64
  plugin :hash_branch_view_subdir

  # Remove if you you need to support file uploads
  plugin :disallow_multipart_parsing

  logger = if ENV['RACK_ENV'] == 'test'
    Class.new{def write(_) end}.new
  else
    $stderr
  end
  plugin :common_logger, logger

  plugin :not_found do
    @page_title = "File Not Found"
    view(:content=>"")
  end

  if ENV['RACK_ENV'] == 'development'
    plugin :exception_page
  else
    def self.freeze
      Sequel::Model.freeze_descendents
      DB.freeze
      super
    end
  end

  plugin :error_handler do |e|
    case e
    when Roda::RodaPlugins::RouteCsrf::InvalidToken
      @page_title = "Invalid Security Token"
      response.status = 400
      view(:content=>"<p>An invalid security token was submitted with this request, and this request could not be processed.</p>")
    when Roda::RodaPlugins::TypecastParams::Error
      @page_title = "Invalid Parameter"
      response.status = 400
      view(:content=>"")
    else
      $stderr.print "#{e.class}: #{e.message}\n"
      $stderr.puts e.backtrace
      next exception_page(e) if ENV['RACK_ENV'] == 'development'
      @page_title = "Internal Server Error"
      view(:content=>"")
    end
  end

  plugin :sessions,
    key: '_RodaBlog.session',
    secret: ENV.send((ENV['RACK_ENV'] == 'development' ? :[] : :delete), 'RODA_BLOG_SESSION_SECRET')

  if Unreloader.autoload?
    plugin :autoload_hash_branches
    autoload_hash_branch_dir('./routes')
  end
  Unreloader.autoload('routes', :delete_hook=>proc{|f| hash_branch(File.basename(f).delete_suffix('.rb'))}){}

  # The view helpers the Rails app gets from Action View.
  def simple_format(text)
    text.split(/\n{2,}/).map { "<p>#{h(it).gsub("\n", "<br />\n")}</p>" }.join("\n\n")
  end

  def long_time(time)
    time.strftime("%B %d, %Y %H:%M")
  end

  def pluralize(count, word)
    "#{count} #{count == 1 ? word : "#{word}s"}"
  end

  def page_param
    typecast_params.pos_int('page', 1)
  end

  route do |r|
    r.public
    check_csrf!

    r.hash_branches('')

    r.root do
      r.redirect '/posts'
    end
  end
end
