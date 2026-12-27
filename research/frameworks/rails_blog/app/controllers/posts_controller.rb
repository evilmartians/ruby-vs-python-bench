class PostsController < ApplicationController
  def index
    @page = [ params.fetch(:page, 1).to_i, 1 ].max
    @total_pages = (Post.count / Post::PER_PAGE.to_f).ceil
    @posts = Post.newest_first.includes(:author, :tags).limit(Post::PER_PAGE).offset((@page - 1) * Post::PER_PAGE)
  end

  def show
    @post = Post.includes(:author, :tags).find(params[:id])
    @comments = @post.comments.order(created_at: :desc, id: :desc).limit(20)
    @comment = Comment.new
  end
end
