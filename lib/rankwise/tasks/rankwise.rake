# frozen_string_literal: true

namespace :rankwise do
  desc "Redeem a Rankwise connect code " \
       "(bundle exec rake 'rankwise:connect[TOKEN,https://your-site.com]')"
  task :connect, %i[token site_url app_url] do |_task, args|
    require "rankwise/cli"

    argv = ["connect", args[:token], "--site-url", args[:site_url]].compact
    argv += ["--app-url", args[:app_url]] if args[:app_url]

    # The gem bin (`bundle exec rankwise-rails connect ...`) is the primary
    # path; this task is a convenience wrapper for Rails-only workflows.
    exit Rankwise::CLI.run(argv)
  end
end
