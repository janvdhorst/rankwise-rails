# frozen_string_literal: true

AR_AVAILABLE =
  begin
    require "active_record"
    require "sqlite3"
    true
  rescue LoadError
    false
  end

RSpec.describe Rankwise::Stores::ActiveRecord, if: AR_AVAILABLE do
  before(:all) do
    ::ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
    ::ActiveRecord::Schema.verbose = false
    ::ActiveRecord::Schema.define do
      create_table :rankwise_articles, force: true do |t|
        t.string :rankwise_id, null: false
        t.string :title
        t.string :slug
        t.text :meta_description
        t.text :html
        t.string :status, null: false, default: "draft"
        t.datetime :published_at
        t.timestamps
      end
      add_index :rankwise_articles, :rankwise_id, unique: true
    end

    # Defined once for the suite; the store defaults to ::RankwiseArticle.
    unless defined?(::RankwiseArticle)
      Object.const_set(:RankwiseArticle, Class.new(::ActiveRecord::Base))
    end
  end

  before { ::RankwiseArticle.delete_all }

  def article(id: "id-1", slug: "post")
    Rankwise::Article.new(
      id: id, title: "Title", slug: slug,
      html: "<p>Body</p>", meta_description: "Meta"
    )
  end

  it "creates a published row and returns id + url" do
    result = described_class.new.put(article, mode: :publish)

    expect(::RankwiseArticle.count).to eq(1)
    row = ::RankwiseArticle.first
    expect(row.rankwise_id).to eq("id-1")
    expect(row.status).to eq("published")
    expect(row.published_at).not_to be_nil
    expect(result).to eq(id: row.id.to_s, url: "/articles/post")
  end

  it "upserts by rankwise_id instead of duplicating on republish" do
    store = described_class.new
    store.put(article(slug: "v1"), mode: :draft)
    store.put(article(slug: "v2"), mode: :publish)

    expect(::RankwiseArticle.count).to eq(1)
    row = ::RankwiseArticle.first
    expect(row.slug).to eq("v2")
    expect(row.status).to eq("published")
  end

  it "preserves the original publication date on republish" do
    store = described_class.new
    store.put(article, mode: :publish)
    published_at = Time.utc(2026, 7, 1)
    ::RankwiseArticle.first.update!(published_at: published_at)

    store.put(article(slug: "updated"), mode: :publish)

    expect(::RankwiseArticle.first.published_at).to eq(published_at)
  end

  it "supports a custom url_builder" do
    result = described_class.new(url_builder: ->(slug) { "/blog/#{slug}" })
                            .put(article(slug: "hello"), mode: :publish)
    expect(result[:url]).to eq("/blog/hello")
  end
end
