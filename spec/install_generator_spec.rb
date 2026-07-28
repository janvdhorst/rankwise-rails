# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require "active_record"
require "rails/generators"
require "rails/generators/migration"
require "generators/rankwise/install_generator"

RSpec.describe Rankwise::Generators::InstallGenerator do
  describe "initializer template" do
    it "loads Rankwise before configuring it" do
      template = File.read(File.expand_path("../lib/generators/rankwise/templates/initializer.rb", __dir__))

      expect(template).to start_with("# frozen_string_literal: true\n\nrequire \"rankwise\"")
    end
  end

  describe ".next_migration_number" do
    it "uses Active Record's migration numbering without loading its generator" do
      Dir.mktmpdir do |dirname|
        File.write(File.join(dirname, "20260723000000_existing.rb"), "")

        expect(described_class.next_migration_number(dirname)).to eq(
          ActiveRecord::Migration.next_migration_number(20_260_723_000_001)
        )
      end
    end
  end

  it "installs an SEO-ready article page and sitemap" do
    Dir.mktmpdir do |destination|
      FileUtils.mkdir_p(File.join(destination, "config"))
      File.write(
        File.join(destination, "config/routes.rb"),
        "Rails.application.routes.draw do\nend\n"
      )

      described_class.new([], {}, destination_root: destination).invoke_all

      controller = File.read(
        File.join(destination, "app/controllers/rankwise_articles_controller.rb")
      )
      show = File.read(
        File.join(destination, "app/views/rankwise_articles/show.html.erb")
      )
      sitemap = File.read(
        File.join(destination, "app/views/rankwise_articles/index.xml.erb")
      )
      model = File.read(File.join(destination, "app/models/rankwise_article.rb"))
      migration = File.read(Dir[File.join(destination, "db/migrate/*")].fetch(0))
      initializer = File.read(File.join(destination, "config/initializers/rankwise.rb"))
      routes = File.read(File.join(destination, "config/routes.rb"))

      expect(controller).to include("RankwiseArticle.published.find_by!(slug: params[:slug])")
      expect(show).to include("rankwise_article_seo_tags(@article)")
      expect(show).to include("rankwise_article_hero_image_tag(@article)")
      expect(sitemap).to include("Rankwise.configuration.site_url")
      expect(model).to include("validates :slug, uniqueness: true")
      expect(migration).to include("add_index :rankwise_articles, :slug, unique: true")
      expect(initializer).to include("config.site_name")
      expect(initializer).to include("config.default_social_image_url")
      expect(initializer).to include("config.require_seo_fields = true")
      expect(routes).to include('get "articles/sitemap.xml"')
      expect(routes).to include("resources :rankwise_articles")
    end
  end
end
