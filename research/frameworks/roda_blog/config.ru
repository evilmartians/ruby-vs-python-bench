dev = ENV['RACK_ENV'] == 'development'

if dev
  require 'logger'
  logger = Logger.new($stdout)
end

require 'rack/unreloader'
Unreloader = Rack::Unreloader.new(subclasses: %w'Roda Sequel::Model', logger: logger, reload: dev, autoload: dev){RodaBlog}
require_relative 'models'
Unreloader.require('app.rb'){'RodaBlog'}
run(dev ? Unreloader : RodaBlog.freeze.app)

unless dev
  Tilt.finalize!
  RubyVM::YJIT.enable if defined?(RubyVM::YJIT.enable)
end
