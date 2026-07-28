# frozen_string_literal: true

require "action_view"

RSpec.describe "Rankwise::SeoHelper" do
  ArticleRecord = Struct.new(
    :title,
    :slug,
    :meta_description,
    :hero_image,
    :published_at,
    :updated_at,
    keyword_init: true
  )

  let(:view) { ActionView::Base.empty.extend(Rankwise::SeoHelper) }
  let(:article) do
    ArticleRecord.new(
      title: "Search & AI",
      slug: "search-and-ai",
      meta_description: "How search changes.",
      hero_image: {
        "url" => "https://cdn.example.com/hero.png",
        "alt" => "Search results",
        "width" => 1200,
        "height" => 630
      },
      published_at: Time.utc(2026, 7, 1, 10),
      updated_at: Time.utc(2026, 7, 2, 11)
    )
  end

  before do
    require "rankwise/seo_helper"

    Rankwise.configure do |config|
      config.site_name = "Debriefing"
      config.site_url = "https://debriefing.io"
      config.publisher_name = "Debriefing"
      config.publisher_logo_url = "https://debriefing.io/icon.png"
      config.default_social_image_url = "https://debriefing.io/default.png"
    end
  end

  it "renders canonical, social, and host-owned BlogPosting metadata" do
    tags = view.rankwise_article_seo_tags(article)

    expect(tags).to include("<title>Search &amp; AI</title>")
    expect(tags).to include('name="description" content="How search changes."')
    expect(tags).to include(
      'rel="canonical" href="https://debriefing.io/articles/search-and-ai"'
    )
    expect(tags).to include('property="og:site_name" content="Debriefing"')
    expect(tags).to include(
      'property="og:image" content="https://cdn.example.com/hero.png"'
    )
    expect(tags).to include('name="twitter:card" content="summary_large_image"')

    json = JSON.parse(tags.match(%r{<script[^>]*>(.+)</script>})[1])
    expect(json).to include(
      "@type" => "BlogPosting",
      "headline" => "Search & AI",
      "datePublished" => "2026-07-01T10:00:00Z",
      "dateModified" => "2026-07-02T11:00:00Z"
    )
    expect(json.fetch("publisher")).to eq(
      "@type" => "Organization",
      "name" => "Debriefing",
      "logo" => {
        "@type" => "ImageObject",
        "url" => "https://debriefing.io/icon.png"
      }
    )
    expect(json.to_s).not_to include("Rankwise")
  end

  it "uses the configured fallback when the article has no image" do
    article.hero_image = nil

    tags = view.rankwise_article_seo_tags(article)

    expect(tags).to include(
      'property="og:image" content="https://debriefing.io/default.png"'
    )
  end

  it "escapes the slug in canonical URLs" do
    article.slug = "search and ai"

    tags = view.rankwise_article_seo_tags(article)

    expect(tags).to include(
      'href="https://debriefing.io/articles/search%20and%20ai"'
    )
  end

  it "renders accessible hero image markup with dimensions" do
    image = view.rankwise_article_hero_image_tag(article)

    expect(image).to include('src="https://cdn.example.com/hero.png"')
    expect(image).to include('alt="Search results"')
    expect(image).to include('width="1200"')
    expect(image).to include('height="630"')
  end
end
