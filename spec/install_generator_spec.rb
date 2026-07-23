# frozen_string_literal: true

require "tmpdir"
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
end
