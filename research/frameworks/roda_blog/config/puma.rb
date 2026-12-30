# Puma's own environment variables, read here so the defaults are visible:
#   WEB_CONCURRENCY  worker processes; 0 (the default) runs Puma in single mode
#   MAX_THREADS      threads per process; 3 by default, like the Rails app's config/puma.rb
#   PORT             port to listen on when no -b is given; 9292 by default
threads_count = Integer(ENV.fetch('MAX_THREADS', 3))
threads threads_count, threads_count

workers Integer(ENV.fetch('WEB_CONCURRENCY', 0))

port ENV.fetch('PORT', 9292)

environment ENV.fetch('RACK_ENV', 'production')

pidfile ENV['PIDFILE'] if ENV['PIDFILE']

# Puma preloads the app when it runs more than one worker. Sequel's advice for
# forking servers: disconnect in the parent so each worker opens its own
# SQLite connections.
before_fork do
  DB.disconnect if defined?(DB)
end
