# frozen_string_literal: true

require "tmpdir"
require "active_record"
require "rails/generators"
require "rails/generators/migration"
require "generators/rankwise/install_generator"

RSpec.describe Rankwise::Generators::InstallGenerator do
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
