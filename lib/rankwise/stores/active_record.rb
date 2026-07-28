# frozen_string_literal: true

require "time"

module Rankwise
  module Stores
    # Built-in ContentStore for database-backed Rails sites (the default). Upserts
    # an article row by `rankwise_id`, stamps status/slug/body, and returns the
    # public URL. Run `rails g rankwise:install` to scaffold the model + migration.
    #
    # ActiveRecord is an OPTIONAL dependency of this gem — it is only touched
    # here, so a static-site install that uses FilesystemMarkdown never loads it.
    #
    #   Rankwise::Stores::ActiveRecord.new
    #   Rankwise::Stores::ActiveRecord.new(model: Post, url_builder: ->(slug) { "/blog/#{slug}" })
    class ActiveRecord
      DEFAULT_MODEL_NAME = "RankwiseArticle"

      # Columns we pass through only when the model actually has them, so a
      # slimmed-down custom model still works.
      OPTIONAL_COLUMNS = %w[outline source_citations hero_image jsonld].freeze

      # @param model [Class, nil] the ActiveRecord model (defaults to
      #   ::RankwiseArticle, resolved lazily so the gem loads without Rails)
      # @param url_builder [#call] maps a slug to the public URL
      #   (default "/articles/:slug"). A root-relative path is fine: since
      #   0.1.1 Rankwise::Rack resolves it against the request's own scheme and
      #   host before answering Rankwise. Return an absolute URL only when the
      #   page is served somewhere else (a CDN, a separate blog host).
      def initialize(model: nil, url_builder: nil)
        @model = model
        @url_builder = url_builder || ->(slug) { "/articles/#{slug}" }
      end

      def put(article, mode:)
        published = (mode == :publish)
        record = model.find_or_initialize_by(rankwise_id: article.id)
        record.title = article.title
        record.slug = article.slug
        record.meta_description = article.meta_description
        record.html = article.html
        record.status = published ? "published" : "draft"
        if published && column?(record, "published_at")
          record.published_at ||= Time.current
        end

        assign_optional(record, "outline", article.outline)
        assign_optional(record, "source_citations", article.source_citations)
        assign_optional(record, "hero_image", article.hero_image)
        assign_optional(record, "jsonld", article.jsonld)

        record.save!

        { id: record.id.to_s, url: @url_builder.call(article.slug) }
      end

      private

      def model
        @model ||= Object.const_get(DEFAULT_MODEL_NAME)
      end

      def column?(record, name)
        record.class.column_names.include?(name)
      end

      def assign_optional(record, name, value)
        return unless OPTIONAL_COLUMNS.include?(name)
        return unless column?(record, name)

        record.public_send("#{name}=", value)
      end
    end
  end
end
