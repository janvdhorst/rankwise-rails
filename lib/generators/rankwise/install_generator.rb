# frozen_string_literal: true

require "rails/generators"
require "rails/generators/migration"

module Rankwise
  module Generators
    # `rails g rankwise:install` scaffolds the database-backed setup: an article
    # model, its migration, and an initializer. Static-site users skip this and
    # use Rankwise::Stores::FilesystemMarkdown instead.
    class InstallGenerator < ::Rails::Generators::Base
      include ::Rails::Generators::Migration

      source_root File.expand_path("templates", __dir__)

      def self.next_migration_number(dirname)
        ::ActiveRecord::Migration.next_migration_number(current_migration_number(dirname) + 1)
      end

      def create_model
        template "rankwise_article.rb", "app/models/rankwise_article.rb"
      end

      def create_migration_file
        migration_template "create_rankwise_articles.rb",
                           "db/migrate/create_rankwise_articles.rb"
      end

      def create_initializer
        template "initializer.rb", "config/initializers/rankwise.rb"
      end

      def create_controller
        template "rankwise_articles_controller.rb",
                 "app/controllers/rankwise_articles_controller.rb"
      end

      def create_views
        template "show.html.erb", "app/views/rankwise_articles/show.html.erb"
        template "index.xml.erb", "app/views/rankwise_articles/index.xml.erb"
      end

      def add_article_routes
        route <<~RUBY
          get "articles/sitemap.xml", to: "rankwise_articles#index",
              defaults: { format: :xml }, as: :rankwise_articles_sitemap
          resources :rankwise_articles, only: :show, path: "articles", param: :slug
        RUBY
      end

      def print_next_steps
        say ""
        say "rankwise-rails installed. Next steps:", :green
        say "  1. Run: rails db:migrate"
        say "  2. Set your site identity in config/initializers/rankwise.rb."
        say "  3. Mount the receiver in config/routes.rb:"
        say "       mount Rankwise::Rack.new(" \
            "content_store: Rankwise::Stores::ActiveRecord.new), at: \"/api/rankwise\""
        say "  4. In the Rankwise dashboard, connect the Ruby on Rails integration."
      end

      # Referenced by the migration template.
      def migration_version
        "[#{::ActiveRecord::Migration.current_version}]"
      end
    end
  end
end
