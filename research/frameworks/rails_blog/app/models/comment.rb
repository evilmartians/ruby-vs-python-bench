class Comment < ApplicationRecord
  belongs_to :post, counter_cache: true

  validates :author_name, :body, presence: true
  validates :body, length: { maximum: 2000 }
end
