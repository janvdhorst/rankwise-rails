# frozen_string_literal: true

require "stringio"

RSpec.describe Rankwise::CLI do
  let(:out) { StringIO.new }
  let(:err) { StringIO.new }

  def run(argv, http: nil, env: {})
    described_class.run(argv, out: out, err: err, env: env, http: http)
  end

  describe "argument parsing" do
    it "fails without a command" do
      expect(run([])).to eq(1)
      expect(err.string).to include("Missing command")
    end

    it "fails on an unknown command" do
      expect(run(["deploy"])).to eq(1)
      expect(err.string).to include('Unknown command "deploy"')
    end

    it "requires a token" do
      expect(run(["connect", "--site-url", "https://x.com"])).to eq(1)
      expect(err.string).to include("Missing <token>")
    end

    it "requires --site-url" do
      expect(run(["connect", "tok"])).to eq(1)
      expect(err.string).to include("Missing --site-url")
    end

    it "rejects an invalid --site-url" do
      expect(run(["connect", "tok", "--site-url", "not-a-url"])).to eq(1)
      expect(err.string).to include("not a valid URL")
    end
  end

  describe "redeem flow" do
    it "posts to /api/rails/sites and prints env lines on success" do
      captured = {}
      http = lambda do |url, body|
        captured[:url] = url
        captured[:body] = body
        [200, { data: {
          integrationId: "int-1", apiKey: "key-abc", sharedSecret: "sec-xyz"
        } }.to_json]
      end

      code = run(["connect", "tok-1", "--site-url", "https://example.com"], http: http)

      expect(code).to eq(0)
      expect(captured[:url]).to eq("https://tryrankwise.com/api/rails/sites")
      expect(captured[:body]).to include(token: "tok-1", siteUrl: "https://example.com")
      expect(captured[:body][:packageVersion]).to eq(Rankwise::VERSION)
      expect(out.string).to include("RANKWISE_API_KEY=key-abc")
      expect(out.string).to include("RANKWISE_SHARED_SECRET=sec-xyz")
      expect(out.string).to include("Integration: int-1")
    end

    it "accepts a flat (non data-wrapped) response" do
      http = ->(_url, _body) do
        [200, { integrationId: "int-2", apiKey: "k", sharedSecret: "s" }.to_json]
      end
      expect(run(["connect", "t", "--site-url", "https://e.com"], http: http)).to eq(0)
      expect(out.string).to include("RANKWISE_API_KEY=k")
    end

    it "honors --app-url and RANKWISE_APP_URL" do
      captured = {}
      http = ->(url, _body) { captured[:url] = url; [200, { integrationId: "i", apiKey: "k", sharedSecret: "s" }.to_json] }

      run(["connect", "t", "--site-url", "https://e.com", "--app-url", "https://staging.test"], http: http)
      expect(captured[:url]).to eq("https://staging.test/api/rails/sites")

      run(["connect", "t", "--site-url", "https://e.com"], http: http, env: { "RANKWISE_APP_URL" => "https://env.test" })
      expect(captured[:url]).to eq("https://env.test/api/rails/sites")
    end

    it "returns 1 with a hint on a non-2xx response" do
      http = ->(_url, _body) { [422, { message: "token_invalid_or_expired" }.to_json] }
      expect(run(["connect", "t", "--site-url", "https://e.com"], http: http)).to eq(1)
      expect(err.string).to include("HTTP 422")
      expect(err.string).to include("token_invalid_or_expired")
      expect(err.string).to include("expire")
    end

    it "returns 1 when the network call raises" do
      http = ->(_url, _body) { raise "connection refused" }
      expect(run(["connect", "t", "--site-url", "https://e.com"], http: http)).to eq(1)
      expect(err.string).to include("could not reach")
    end

    it "returns 1 when credentials are missing from a 200 response" do
      http = ->(_url, _body) { [200, { data: {} }.to_json] }
      expect(run(["connect", "t", "--site-url", "https://e.com"], http: http)).to eq(1)
      expect(err.string).to include("missing credentials")
    end
  end
end
