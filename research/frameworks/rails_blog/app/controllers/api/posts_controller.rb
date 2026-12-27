class Api::PostsController < ApplicationController
  def index
    @page = [ params.fetch(:page, 1).to_i, 1 ].max
    @posts = Post.newest_first.includes(:author, :tags).limit(Post::PER_PAGE).offset((@page - 1) * Post::PER_PAGE)
  end
end
