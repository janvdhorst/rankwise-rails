# frozen_string_literal: true

require_relative "lib/rankwise/version"

Gem::Specification.new do |spec|
  spec.name = "rankwise-rails"
  spec.version = Rankwise::VERSION
  spec.authors = ["Rankwise"]
  spec.email = ["hello@tryrankwise.com"]

  spec.summary = "Receive HMAC-signed article publishes from Rankwise in any " \
                 "Rack app (Rails, Sinatra, Hanami)."
  spec.description = "A drop-in Rack receiver plus a pluggable ContentStore " \
                     "and a connect CLI, so any Ruby web app can be a Rankwise " \
                     "publish destination. The Ruby counterpart of @rankwise/next."
  spec.homepage = "https://tryrankwise.com"
  # Proprietary (owner decision 2026-07-27): the Rankwise Software Licence in
  # LICENSE, which grants customers the right to install and run this in
  # connection with the Rankwise service but nothing more. "Nonstandard" is the
  # value RubyGems itself prescribes for a licence with no SPDX identifier.
  spec.license = "Nonstandard"
  spec.required_ruby_version = ">= 2.7.0"

  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "source_code_uri" => "https://github.com/janvdhorst/rankwise-rails",
    "documentation_uri" => "https://github.com/janvdhorst/rankwise-rails#readme",
    # Locks `gem push` to an MFA-protected account.
    "rubygems_mfa_required" => "true"
  }

  # Files are enumerated explicitly (the gem lives inside a monorepo, so
  # `git ls-files` would over-collect).
  spec.files = Dir.glob(
    ["lib/**/*", "exe/*", "README.md", "LICENSE"],
    File::FNM_DOTMATCH
  ).reject { |path| File.directory?(path) }

  spec.bindir = "exe"
  spec.executables = ["rankwise-rails"]
  spec.require_paths = ["lib"]

  # Runtime: only Rack. ActiveRecord / Rails are optional (touched lazily by the
  # ActiveRecord store, the railtie, and the generator).
  spec.add_dependency "rack", ">= 2.0"

  spec.add_development_dependency "rack-test", ">= 1.1"
  spec.add_development_dependency "rake", ">= 13.0"
  spec.add_development_dependency "rspec", "~> 3.0"
end
