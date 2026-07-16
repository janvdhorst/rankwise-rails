# frozen_string_literal: true

module Rankwise
  # The article Rankwise pushes to your site (wire protocol 1), parsed from the
  # signed request body into a plain value object with symbol accessors.
  #
  # +id+ is the upsert key: a republish of the same article carries the same id
  # and your ContentStore must update the previously stored content, never
  # create a duplicate.
  #
  # +html+ is sanitized upstream by Rankwise, but treat it as trusted ONLY
  # after HMAC verification — Rankwise::Rack verifies the signature before your
  # ContentStore ever sees the payload.
  class Article
    attr_reader :id, :title, :slug, :html, :meta_description,
                :outline, :keyword, :source_citations, :hero_image, :jsonld

    # rubocop:disable Metrics/ParameterLists
    def initialize(id:, title:, slug:, html:, meta_description:,
                   outline: nil, keyword: nil, source_citations: nil,
                   hero_image: nil, jsonld: nil)
      @id = id
      @title = title
      @slug = slug
      @html = html
      @meta_description = meta_description
      @outline = outline
      @keyword = keyword
      @source_citations = source_citations
      @hero_image = hero_image
      @jsonld = jsonld
    end
    # rubocop:enable Metrics/ParameterLists

    def to_h
      {
        id: id,
        title: title,
        slug: slug,
        html: html,
        meta_description: meta_description,
        outline: outline,
        keyword: keyword,
        source_citations: source_citations,
        hero_image: hero_image,
        jsonld: jsonld
      }
    end
  end
end
