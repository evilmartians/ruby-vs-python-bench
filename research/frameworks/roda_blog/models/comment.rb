# frozen_string_literal: true
class Comment < Sequel::Model
  plugin :timestamps
  plugin :validation_helpers

  many_to_one :post

  # validates_presence below covers the NOT NULL columns, with blank strings too.
  skip_auto_validations(:not_null)

  def validate
    super
    validates_presence [:author_name, :body]
    validates_max_length 2000, :body
  end

  # The counter cache: Sequel has no counter_cache option, so the hook does
  # the UPDATE Rails' counter_cache issues, inside the same transaction.
  def after_create
    super
    Post.where(id: post_id).update(comments_count: Sequel[:comments_count] + 1)
  end
end
