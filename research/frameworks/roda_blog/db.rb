# frozen_string_literal: true
begin
  require_relative '.env.rb'
rescue LoadError
end

require 'sequel/core'

ENV['RACK_ENV'] ||= 'development'

# Times are stored and read as UTC, as Rails and Django do by default.
Sequel.default_timezone = :utc

# Delete RODA_BLOG_DATABASE_URL from the environment, so it isn't accidently
# passed to subprocesses.  The default is a SQLite file per environment.
#
# The PRAGMAs and IMMEDIATE transactions are the SQLite settings Rails 8
# applies by default, which the Django app was given as well.
DB = Sequel.connect(
  ENV.delete('RODA_BLOG_DATABASE_URL') || "sqlite://#{__dir__}/db/#{ENV['RACK_ENV']}.sqlite3",
  timeout: 5000,
  connect_sqls: [
    'PRAGMA journal_mode = WAL',
    'PRAGMA synchronous = NORMAL',
    'PRAGMA mmap_size = 134217728',
    'PRAGMA journal_size_limit = 67108864',
    'PRAGMA cache_size = 2000',
  ]
)
DB.transaction_mode = :immediate
