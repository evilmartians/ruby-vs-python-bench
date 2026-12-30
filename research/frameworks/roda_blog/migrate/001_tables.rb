# frozen_string_literal: true
Sequel.migration do
  change do
    create_table(:authors) do
      primary_key :id
      String :name, null: false
      String :email, null: false
      String :bio, text: true, null: false
    end

    create_table(:tags) do
      primary_key :id
      String :name, null: false, unique: true
    end

    create_table(:posts) do
      primary_key :id
      foreign_key :author_id, :authors, null: false, index: true
      String :title, null: false
      String :slug, null: false, unique: true
      String :body, text: true, null: false
      DateTime :published_at, null: false, index: true
      Integer :comments_count, null: false, default: 0
    end

    create_table(:post_tags) do
      primary_key :id
      foreign_key :post_id, :posts, null: false, index: true
      foreign_key :tag_id, :tags, null: false, index: true
    end

    create_table(:comments) do
      primary_key :id
      foreign_key :post_id, :posts, null: false, index: true
      String :author_name, null: false
      String :body, text: true, null: false
      DateTime :created_at, null: false
    end
  end
end
