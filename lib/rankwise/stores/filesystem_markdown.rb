# frozen_string_literal: true

require "json"
require "fileutils"
require "time"

module Rankwise
  module Stores
    # Built-in ContentStore for file-based Ruby sites (Bridgetown, Jekyll,
    # Middleman): writes `<slug>.md` (YAML frontmatter + the article HTML as the
    # body) into +dir+. The direct analog of @rankwise/next's fsMdxStore.
    #
    # Upserts by Rankwise article id via a small `.rankwise-index.json` in the
    # same directory — republishing under a new slug removes the old file.
    # Assumes a single writer (the Rankwise push handler).
    #
    # The HTML body is stored as-is. It is sanitized upstream by Rankwise, but
    # only trust it after HMAC verification — which Rankwise::Rack performs
    # before this store runs.
    class FilesystemMarkdown
      INDEX_FILE = ".rankwise-index.json"
      SAFE_SLUG = /\A[A-Za-z0-9][A-Za-z0-9._-]*\z/.freeze

      # @param dir [String] directory to write `<slug>.md` files into
      # @param url_prefix [String] prepended to the slug to form the returned
      #   URL (e.g. "https://example.com/blog"). Defaults to "/" (root-relative),
      #   which is fine: since 0.1.1 Rankwise::Rack resolves a relative URL
      #   against the request's own scheme and host before answering Rankwise.
      def initialize(dir, url_prefix: "/")
        @dir = dir
        @url_prefix = url_prefix
      end

      def put(article, mode:)
        assert_safe_slug(article.slug)
        FileUtils.mkdir_p(@dir)

        index = read_index
        previous_slug = index[article.id]
        if previous_slug && previous_slug != article.slug
          assert_safe_slug(previous_slug)
          File.delete(file_for(previous_slug)) if File.exist?(file_for(previous_slug))
        end

        File.write(file_for(article.slug), build_markdown(article, mode != :publish))

        index[article.id] = article.slug
        File.write(index_path, "#{JSON.pretty_generate(index)}\n")

        { id: article.id, url: build_url(article.slug) }
      end

      private

      def index_path
        File.join(@dir, INDEX_FILE)
      end

      def file_for(slug)
        File.join(@dir, "#{slug}.md")
      end

      # Reject anything that could escape the content directory.
      def assert_safe_slug(slug)
        return if slug.is_a?(String) && slug.match?(SAFE_SLUG) && !slug.include?("..")

        raise ArgumentError, "FilesystemMarkdown: unsafe slug #{slug.inspect}"
      end

      def read_index
        raw = File.read(index_path)
        parsed = JSON.parse(raw)
        return {} unless parsed.is_a?(Hash)

        parsed.select { |_k, v| v.is_a?(String) }
      rescue Errno::ENOENT
        {}
      rescue JSON::ParserError
        # Corrupt index: start fresh. Worst case a renamed slug leaves the old
        # .md file behind, which is visible and fixable — never wrong content.
        {}
      end

      # JSON string escaping is valid YAML for double-quoted scalars.
      def yaml_string(value)
        value.to_s.to_json
      end

      def build_markdown(article, draft)
        frontmatter = [
          "---",
          "title: #{yaml_string(article.title)}",
          "description: #{yaml_string(article.meta_description)}",
          "rankwise_id: #{yaml_string(article.id)}",
          "date: #{yaml_string(Time.now.utc.iso8601)}",
          "draft: #{draft}",
          "---"
        ].join("\n")
        "#{frontmatter}\n\n#{article.html}\n"
      end

      def build_url(slug)
        if @url_prefix.end_with?("/")
          "#{@url_prefix}#{slug}"
        else
          "#{@url_prefix}/#{slug}"
        end
      end
    end
  end
end
