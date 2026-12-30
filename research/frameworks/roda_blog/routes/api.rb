# frozen_string_literal: true
class RodaBlog
  hash_branch('api') do |r|
    # GET /api/posts?page=N
    r.get 'posts' do
      page = page_param
      posts = Post.newest_first.with_listing_associations.page(page).all

      {
        page:,
        posts: posts.map do |post|
          {
            id: post.id,
            title: post.title,
            slug: post.slug,
            excerpt: post.excerpt,
            published_at: post.published_at.utc.iso8601,
            author: post.author.name,
            tags: post.tag_names,
            comments_count: post.comments_count,
          }
        end
      }
    end
  end
end
