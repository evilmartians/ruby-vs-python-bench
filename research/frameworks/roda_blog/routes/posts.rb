# frozen_string_literal: true
class RodaBlog
  hash_branch('posts') do |r|
    # GET /posts?page=N
    r.get true do
      @page = page_param
      @total_pages = (Post.count / Post::PER_PAGE.to_f).ceil
      @posts = Post.newest_first.with_listing_associations.page(@page).all
      view 'index'
    end

    r.on Integer do |id|
      # GET /posts/:id
      r.get true do
        # Eager loading runs in #all, not #first.
        next unless @post = Post.with_listing_associations.where(id:).all.first
        @comments = @post.newest_comments
        @comment = Comment.new
        view 'show'
      end

      # POST /posts/:id/comments
      r.post 'comments' do
        next unless @post = Post[id]
        tp = typecast_params
        @comment = Comment.new(post_id: @post.id, author_name: tp.str('author_name'), body: tp.str('body'))

        if @comment.save(raise_on_failure: false)
          r.redirect "/posts/#{@post.id}"
        else
          @comments = @post.newest_comments
          response.status = 422
          view 'show'
        end
      end
    end
  end
end
