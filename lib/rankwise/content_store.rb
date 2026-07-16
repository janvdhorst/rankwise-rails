# frozen_string_literal: true

module Rankwise
  # The extension point that adapts Rankwise publishing to how YOUR site stores
  # content — a database, Markdown files, a headless CMS, anything.
  #
  # A ContentStore is any object that responds to:
  #
  #   put(article, mode:) -> { id: <string>, url: <string> }
  #
  # Contract:
  # - upsert by `article.id` (a republish carries the same id and must update
  #   the previously stored content, never create a duplicate)
  # - `mode: :publish` must make the article live; `mode: :draft` must store it
  #   without making it publicly visible
  # - raise on failure (Rankwise::Rack responds `500 { "error": "store_error" }`);
  #   never fake success
  #
  # This module is documentation only — you do not need to subclass it. The gem
  # ships two ready-made stores: Rankwise::Stores::ActiveRecord (the Rails
  # default) and Rankwise::Stores::FilesystemMarkdown (static sites).
  module ContentStore
    # @param article [Rankwise::Article]
    # @param mode [Symbol] :draft or :publish
    # @return [Hash] must contain :id and :url string values
    def put(article, mode:)
      raise NotImplementedError, "#{self.class} must implement #put(article, mode:)"
    end
  end
end
