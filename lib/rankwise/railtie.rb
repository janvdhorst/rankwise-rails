# frozen_string_literal: true

require "rails/railtie"

module Rankwise
  # Loaded automatically inside a Rails app (see lib/rankwise.rb). Wires up the
  # `rails g rankwise:install` generator and the `rankwise:connect` rake task.
  # Mounting the route stays explicit (in config/routes.rb) — no auto-mount
  # magic, mirroring the @rankwise/next "add the route yourself" posture.
  class Railtie < ::Rails::Railtie
    initializer "rankwise.action_view" do
      ActiveSupport.on_load(:action_view) { include Rankwise::SeoHelper }
    end

    rake_tasks do
      load File.expand_path("tasks/rankwise.rake", __dir__)
    end

    generators do
      require_relative "../generators/rankwise/install_generator"
    end
  end
end
