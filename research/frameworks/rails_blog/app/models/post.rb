class Post < ApplicationRecord
  PER_PAGE = 25

  belongs_to :author
  has_many :comments
  has_many :post_tags
  has_many :tags, through: :post_tags

  scope :newest_first, -> { order(published_at: :desc, id: :desc) }

  def excerpt = body.truncate(200, omission: "…")
end
