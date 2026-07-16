# frozen_string_literal: true

require "json"
require "uri"

require_relative "version"

module Rankwise
  # Connect CLI: redeems a Rankwise connect code against /api/rails/sites and
  # prints the RANKWISE_API_KEY / RANKWISE_SHARED_SECRET env lines to add to
  # your deployment.
  #
  #   bundle exec rankwise-rails connect <token> --site-url https://example.com
  #
  # The +http+ dependency is injectable for tests: a callable taking
  # (url_string, body_hash) and returning [status_integer, body_string].
  class CLI
    DEFAULT_APP_URL = "https://tryrankwise.com"

    USAGE = <<~USAGE
      Usage:
        rankwise-rails connect <token> --site-url <url> [--app-url <url>]

      Arguments:
        <token>       Connect code minted in the Rankwise dashboard
                      (Integrations -> Ruby on Rails -> Connect)

      Options:
        --site-url    Public base URL of YOUR Rails site, e.g. https://example.com
        --app-url     Rankwise app URL (default: #{DEFAULT_APP_URL},
                      env: RANKWISE_APP_URL)
    USAGE

    def self.run(argv, out: $stdout, err: $stderr, env: ENV, http: nil)
      new(out: out, err: err, env: env, http: http).run(argv)
    end

    def initialize(out: $stdout, err: $stderr, env: ENV, http: nil)
      @out = out
      @err = err
      @env = env
      @http = http || method(:default_http)
    end

    def run(argv)
      args = parse_args(argv)
      unless args[:ok]
        @err.puts("Error: #{args[:message]}\n\n#{USAGE}")
        return 1
      end

      endpoint = "#{args[:app_url].chomp('/')}/api/rails/sites"
      status, body = perform(endpoint, {
        token: args[:token],
        siteUrl: args[:site_url],
        packageVersion: VERSION
      })
      return 1 if status.nil? # perform already printed the network error

      payload = safe_json(body)

      unless (200..299).cover?(status)
        detail = extract_detail(payload, body)
        @err.puts("Error: connect failed (HTTP #{status})#{detail ? ": #{detail}" : ''}")
        @err.puts("Hint: connect codes expire after ~30 minutes — mint a fresh " \
                  "one from the Rankwise dashboard if this one is stale.")
        return 1
      end

      credentials = extract_credentials(payload)
      unless credentials
        @err.puts("Error: unexpected response from Rankwise (missing credentials)")
        return 1
      end

      print_success(credentials)
      0
    end

    private

    def parse_args(argv)
      return err("Missing command") if argv.empty?
      return err("Unknown command \"#{argv[0]}\"") unless argv[0] == "connect"

      token = nil
      flags = {}
      i = 1
      while i < argv.length
        arg = argv[i]
        if ["--site-url", "--app-url"].include?(arg)
          value = argv[i + 1]
          return err("#{arg} requires a value") if value.nil? || value.start_with?("--")

          flags[arg] = value
          i += 2
        elsif arg.start_with?("--")
          return err("Unknown option \"#{arg}\"")
        elsif token.nil?
          token = arg
          i += 1
        else
          return err("Unexpected argument \"#{arg}\"")
        end
      end

      return err("Missing <token>") if token.nil?

      site_url = flags["--site-url"]
      return err("Missing --site-url") if site_url.nil?
      return err("--site-url is not a valid URL: #{site_url}") unless valid_url?(site_url)

      app_url = flags["--app-url"] || @env["RANKWISE_APP_URL"] || DEFAULT_APP_URL
      return err("--app-url is not a valid URL: #{app_url}") unless valid_url?(app_url)

      { ok: true, token: token, site_url: site_url, app_url: app_url }
    end

    def valid_url?(value)
      uri = URI.parse(value)
      uri.is_a?(URI::HTTP) && !uri.host.nil?
    rescue URI::InvalidURIError
      false
    end

    def perform(endpoint, body)
      @http.call(endpoint, body)
    rescue StandardError => e
      @err.puts("Error: could not reach #{endpoint} (#{e.message})")
      [nil, nil]
    end

    def default_http(endpoint, body)
      require "net/http"
      uri = URI.parse(endpoint)
      request = Net::HTTP::Post.new(uri)
      request["content-type"] = "application/json"
      request.body = body.to_json
      response = Net::HTTP.start(uri.host, uri.port,
                                 use_ssl: uri.scheme == "https") do |http|
        http.request(request)
      end
      [response.code.to_i, response.body]
    end

    def safe_json(body)
      return nil if body.nil?

      JSON.parse(body)
    rescue JSON::ParserError
      nil
    end

    def extract_detail(payload, body)
      if payload.is_a?(Hash)
        detail = payload["message"] || payload["error"]
        return detail if detail.is_a?(String)
      end
      body.is_a?(String) ? body[0, 200] : nil
    end

    # Accepts both `{ ...credentials }` and `{ "data": { ...credentials } }`.
    def extract_credentials(payload)
      return nil unless payload.is_a?(Hash)

      candidate = payload["data"].is_a?(Hash) ? payload["data"] : payload
      integration_id = candidate["integrationId"]
      api_key = candidate["apiKey"]
      shared_secret = candidate["sharedSecret"]
      return nil unless [integration_id, api_key, shared_secret].all? { |v| v.is_a?(String) }

      { integration_id: integration_id, api_key: api_key, shared_secret: shared_secret }
    end

    def print_success(credentials)
      @out.puts("Connected. Integration: #{credentials[:integration_id]}")
      @out.puts("")
      @out.puts("Add these environment variables to your Rails deployment:")
      @out.puts("")
      @out.puts("RANKWISE_API_KEY=#{credentials[:api_key]}")
      @out.puts("RANKWISE_SHARED_SECRET=#{credentials[:shared_secret]}")
      @out.puts("")
      @out.puts("Next steps:")
      @out.puts("  1. Set the env vars and redeploy — they only take effect after a deploy.")
      @out.puts("     (Rotating credentials later also requires a redeploy.)")
      @out.puts("  2. Make sure your routes mount Rankwise::Rack (see the rankwise-rails README).")
      @out.puts('  3. Back in Rankwise, use "Check connection now" — the integration flips ' \
                "to Connected once the signed ping succeeds.")
    end

    def err(message)
      { ok: false, message: message }
    end
  end
end
