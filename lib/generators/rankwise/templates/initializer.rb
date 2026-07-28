# frozen_string_literal: true

require "rankwise"

# Rankwise self-host receiver configuration.
#
# Credentials default to the RANKWISE_API_KEY / RANKWISE_SHARED_SECRET env vars
# (printed by `bundle exec rankwise-rails connect ...`). Set them in your
# deployment's environment and redeploy — rotation is a redeploy with new values.
Rankwise.configure do |config|
  # The default database-backed store. Swap for Rankwise::Stores::FilesystemMarkdown
  # (static sites) or your own object responding to #put(article, mode:).
  config.content_store = Rankwise::Stores::ActiveRecord.new

  # Identity used for canonical, social, and BlogPosting metadata.
  config.site_name = "Your Site"
  config.site_url = "https://example.com"
  config.publisher_name = "Your Site"
  config.publisher_logo_url = "https://example.com/icon.png"
  config.default_social_image_url = "https://example.com/og/default-article.png"
  config.require_seo_fields = true

  # Max allowed clock skew for signed requests, in seconds (default 600).
  # config.replay_tolerance = 600
end

# Then mount the receiver in config/routes.rb:
#
#   mount Rankwise::Rack.new, at: "/api/rankwise"
#
# (Rankwise::Rack.new with no args uses the content_store configured above.)
