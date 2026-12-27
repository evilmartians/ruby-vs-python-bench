class CommentsController < ApplicationController
  def create
    @post = Post.find(params[:post_id])
    @comment = @post.comments.new(comment_params)

    if @comment.save
      redirect_to @post
    else
      @comments = @post.comments.order(created_at: :desc, id: :desc).limit(20)
      render "posts/show", status: :unprocessable_entity
    end
  end

  private
    def comment_params
      params.expect(comment: [ :author_name, :body ])
    end
end
