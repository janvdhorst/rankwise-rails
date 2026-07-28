# frozen_string_literal: true

module Rankwise
  # Global configuration, set via `Rankwise.configure`. Every field can also be
  # supplied per-mount to `Rankwise::Rack.new(...)`, which takes precedence.
  #
  #   Rankwise.configure do |config|
  #     config.content_store    = Rankwise::Stores::ActiveRecord.new
  #     config.replay_tolerance = 600 # seconds
  #   end
  class Configuration
    # A ContentStore: any object responding to
    # `#put(article, mode:) -> { id:, url: }` (see Rankwise::ContentStore).
    attr_accessor :content_store

    # Credentials. Default to the RANKWISE_API_KEY / RANKWISE_SHARED_SECRET env
    # vars (read per request), so rotation is a redeploy with new env values.
    attr_accessor :api_key, :shared_secret

    # Max allowed clock skew for signed requests, in seconds. Default 600 (10m),
    # matching the Rankwise server and the @rankwise/next package.
    attr_accessor :replay_tolerance

    # Host identity used by the Rails SEO helper.
    attr_accessor :site_name, :site_url, :publisher_name,
                  :publisher_logo_url, :default_social_image_url,
                  :require_seo_fields

    def initialize
      @replay_tolerance = 600
    end
  end

  class << self
    def configuration
      @configuration ||= Configuration.new
    end

    def configure
      yield(configuration) if block_given?
      configuration
    end

    # Test/reset hook.
    def reset_configuration!
      @configuration = Configuration.new
    end
  end
end
