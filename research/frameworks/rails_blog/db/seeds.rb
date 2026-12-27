# Loads the shared blog data written by ../seed/make_seed.py.
data = JSON.parse(File.read(ENV.fetch("SEED_JSON", Rails.root.join("../seed/seed.json").to_s)))
now = Time.current
stamp = ->(rows, from = nil) { rows.map { |row| row.merge("created_at" => row[from] || now, "updated_at" => row[from] || now) } }

ActiveRecord::Base.transaction do
  Author.insert_all!(stamp.(data["authors"]))
  Tag.insert_all!(stamp.(data["tags"]))
  data["posts"].each_slice(500) { Post.insert_all!(stamp.(it, "published_at")) }
  data["post_tags"].each_slice(2000) { PostTag.insert_all!(stamp.(it)) }
  data["comments"].each_slice(2000) { Comment.insert_all!(stamp.(it, "created_at")) }
end
puts "#{Author.count} authors, #{Post.count} posts, #{Comment.count} comments, #{Tag.count} tags"
