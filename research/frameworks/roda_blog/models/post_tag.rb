# frozen_string_literal: true
class PostTag < Sequel::Model
  many_to_one :post
  many_to_one :tag
end
