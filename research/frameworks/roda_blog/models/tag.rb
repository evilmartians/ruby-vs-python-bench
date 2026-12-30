# frozen_string_literal: true
class Tag < Sequel::Model
  one_to_many :post_tags
end
