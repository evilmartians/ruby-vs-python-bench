# frozen_string_literal: true
class Post < Sequel::Model
  PER_PAGE = 25

  many_to_one :author
  one_to_many :comments
  # Tags go through the post_tags model, as in the Rails app (has_many
  # :tags, through: :post_tags), so eager loading runs the same two queries.
  one_to_many :post_tags

  dataset_module do
    order :newest_first, Sequel.desc(:published_at), Sequel.desc(:id)

    def page(number)
      limit(PER_PAGE, (number - 1) * PER_PAGE)
    end

    def with_listing_associations
      eager(:author, post_tags: :tag)
    end
  end

  def tag_names
    post_tags.map { it.tag.name }.sort
  end

  def newest_comments
    comments_dataset.reverse(:created_at, :id).limit(20).all
  end

  def excerpt
    body.length > 200 ? "#{body[0, 199]}…" : body
  end
end
