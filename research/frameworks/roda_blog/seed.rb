# frozen_string_literal: true
# Loads the shared blog data written by ../seed/make_seed.py.
# Usage: RACK_ENV=production ruby seed.rb [path/to/seed.json]
require 'json'
require 'time'
require_relative 'db'

data = JSON.parse(File.read(ARGV[0] || ENV.fetch('SEED_JSON', File.expand_path('../seed/seed.json', __dir__))))
times = ->(rows, column) { rows.map { |row| row.merge(column => Time.iso8601(row[column])) } }

DB.transaction do
  DB[:authors].multi_insert(data['authors'])
  DB[:tags].multi_insert(data['tags'])
  DB[:posts].multi_insert(times.(data['posts'], 'published_at'), slice: 500)
  DB[:post_tags].multi_insert(data['post_tags'], slice: 2000)
  DB[:comments].multi_insert(times.(data['comments'], 'created_at'), slice: 2000)
end
puts %i[authors posts comments tags post_tags].map { "#{DB[it].count} #{it}" }.join(', ')
