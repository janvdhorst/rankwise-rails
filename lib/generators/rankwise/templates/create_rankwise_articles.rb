# frozen_string_literal: true

class CreateRankwiseArticles < ActiveRecord::Migration<%= migration_version %>
  def change
    create_table :rankwise_articles do |t|
      t.string  :rankwise_id, null: false
      t.string  :title,       null: false
      t.string  :slug,        null: false
      t.text    :meta_description
      t.text    :html
      t.string  :status, null: false, default: "draft"

      # Optional passthrough columns (jsonb on Postgres; the store writes them
      # only when present, so you may drop any you don't need).
      t.jsonb   :outline
      t.jsonb   :source_citations
      t.jsonb   :hero_image
      t.jsonb   :jsonld

      t.datetime :published_at

      t.timestamps
    end

    add_index :rankwise_articles, :rankwise_id, unique: true
    add_index :rankwise_articles, :slug, unique: true
  end
end
