# frozen_string_literal: true

require_relative "rankwise/version"
require_relative "rankwise/configuration"
require_relative "rankwise/article"
require_relative "rankwise/content_store"
require_relative "rankwise/rack"

module Rankwise
  # Built-in ContentStores are autoloaded so requiring the gem never pulls in
  # ActiveRecord — a FilesystemMarkdown (static-site) install stays dependency-free.
  module Stores
    autoload :FilesystemMarkdown, "rankwise/stores/filesystem_markdown"
    autoload :ActiveRecord, "rankwise/stores/active_record"
  end

  autoload :CLI, "rankwise/cli"
  autoload :SeoHelper, "rankwise/seo_helper"
end

# Register the generator + rake task when running inside Rails.
require_relative "rankwise/railtie" if defined?(::Rails::Railtie)
