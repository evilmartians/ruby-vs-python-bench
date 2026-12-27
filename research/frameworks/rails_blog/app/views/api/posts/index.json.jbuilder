json.page @page
json.posts @posts do |post|
  json.(post, :id, :title, :slug, :excerpt)
  json.published_at post.published_at.utc.iso8601
  json.author post.author.name
  json.tags post.tags.map(&:name).sort
  json.comments_count post.comments_count
end
