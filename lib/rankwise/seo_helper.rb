# frozen_string_literal: true

require "json"
require "uri"

module Rankwise
  module SeoHelper
    def rankwise_article_seo_tags(article)
      image = article_image(article)
      canonical = article_canonical_url(article)
      tags = [
        tag.title(article.title),
        tag.meta(name: "description", content: article.meta_description),
        tag.link(rel: "canonical", href: canonical),
        tag.meta(property: "og:type", content: "article"),
        tag.meta(property: "og:site_name", content: Rankwise.configuration.site_name),
        tag.meta(property: "og:title", content: article.title),
        tag.meta(property: "og:description", content: article.meta_description),
        tag.meta(property: "og:url", content: canonical),
        (tag.meta(property: "og:image", content: image) if image),
        tag.meta(name: "twitter:card", content: "summary_large_image"),
        tag.meta(name: "twitter:title", content: article.title),
        tag.meta(name: "twitter:description", content: article.meta_description),
        (tag.meta(name: "twitter:image", content: image) if image),
        tag.script(
          json_escape(JSON.generate(structured_data(article, canonical, image))).html_safe,
          type: "application/ld+json"
        )
      ]

      safe_join(tags.compact, "\n")
    end

    def rankwise_article_hero_image_tag(article)
      image = article_image(article)
      return unless image

      hero = article.hero_image || {}
      image_tag(
        image,
        alt: hash_value(hero, :alt) || article.title,
        width: hash_value(hero, :width),
        height: hash_value(hero, :height),
        loading: "eager",
        fetchpriority: "high"
      )
    end

    private

    def article_canonical_url(article)
      site_url = Rankwise.configuration.site_url.to_s.sub(%r{/$}, "")
      slug = URI.encode_www_form_component(article.slug).gsub("+", "%20")
      "#{site_url}/articles/#{slug}"
    end

    def article_image(article)
      hash_value(article.hero_image, :url) ||
        Rankwise.configuration.default_social_image_url
    end

    def structured_data(article, canonical, image)
      config = Rankwise.configuration
      publisher_name = config.publisher_name || config.site_name

      {
        "@context" => "https://schema.org",
        "@type" => "BlogPosting",
        "mainEntityOfPage" => canonical,
        "headline" => article.title,
        "description" => article.meta_description,
        "image" => image,
        "datePublished" => article.published_at&.iso8601,
        "dateModified" => article.updated_at&.iso8601,
        "author" => organization(publisher_name),
        "publisher" => organization(publisher_name, config.publisher_logo_url)
      }.compact
    end

    def organization(name, logo = nil)
      return unless name

      organization = { "@type" => "Organization", "name" => name }
      if logo
        organization["logo"] = { "@type" => "ImageObject", "url" => logo }
      end
      organization
    end

    def hash_value(hash, key)
      return unless hash

      hash[key] || hash[key.to_s]
    end
  end
end
