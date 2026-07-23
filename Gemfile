# frozen_string_literal: true

source "https://rubygems.org"

# Runtime + dev dependencies come from the gemspec.
gemspec

# ActiveRecord + sqlite3 are only needed to exercise the ActiveRecord store in
# the test suite — they are NOT runtime dependencies of the gem.
group :test do
  gem "activerecord", ">= 6.1"
  gem "railties", ">= 6.1"
  gem "sqlite3", ">= 1.4"
end
