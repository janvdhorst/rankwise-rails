# frozen_string_literal: true

require "rack/test"

RSpec.describe Rankwise::Rack do
  include ::Rack::Test::Methods

  let(:api_key) { "test-api-key" }
  let(:shared_secret) { "test-shared-secret" }
  let(:store) { CapturingStore.new(result: { id: "row-1", url: "/articles/demo" }) }

  def app
    @app ||= described_class.new(
      content_store: store,
      api_key: api_key,
      shared_secret: shared_secret,
      require_seo_fields: true
    )
  end

  def sign(raw, secret: shared_secret)
    OpenSSL::HMAC.hexdigest("SHA256", secret, raw)
  end

  def signed_post(body, secret: shared_secret, key: api_key, path: "/articles")
    raw = body.is_a?(String) ? body : body.to_json
    header "X-Rankwise-Api-Key", key
    header "X-Rankwise-Signature", sign(raw, secret: secret)
    header "Content-Type", "application/json"
    post path, raw
  end

  def fresh_meta(protocol: Rankwise::PROTOCOL_VERSION)
    { "sentAt" => Time.now.utc.iso8601, "protocol" => protocol }
  end

  def publish_body(status: "publish", overrides: {})
    {
      "article" => {
        "id" => "article-uuid",
        "title" => "Demo Article",
        "slug" => "demo-article",
        "html" => "<p>Body</p>",
        "metaDescription" => "Desc",
        "outline" => {},
        "heroImage" => { "url" => "https://cdn.example.com/hero.png", "alt" => "Hero" }
      }.merge(overrides),
      "settings" => { "status" => status },
      "meta" => fresh_meta
    }
  end

  describe "GET /health" do
    it "returns package metadata without auth" do
      get "/health"
      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body).to include(
        "ok" => true,
        "package" => "rankwise-rails",
        "version" => Rankwise::VERSION,
        "protocol" => Rankwise::PROTOCOL_VERSION
      )
    end
  end

  describe "signed validate ping" do
    it "returns a pong" do
      signed_post({ "ping" => "rankwise_validate", "meta" => fresh_meta })
      expect(last_response.status).to eq(200)
      expect(JSON.parse(last_response.body)).to include("pong" => true)
      expect(store.calls).to be_empty
    end
  end

  describe "publish" do
    it "verifies the signature, stores the article, and returns id/url/status" do
      signed_post(publish_body(status: "publish"))

      expect(last_response.status).to eq(200)
      expect(JSON.parse(last_response.body)).to eq(
        # The store returned "/articles/demo"; the handler absolutizes against
        # the request host (Rack::Test defaults to example.org).
        "id" => "row-1", "url" => "http://example.org/articles/demo",
        "status" => "published"
      )

      call = store.calls.fetch(0)
      expect(call[:mode]).to eq(:publish)
      article = call[:article]
      expect(article).to be_a(Rankwise::Article)
      expect(article.id).to eq("article-uuid")
      expect(article.slug).to eq("demo-article")
      expect(article.meta_description).to eq("Desc")
      expect(article.hero_image).to eq(url: "https://cdn.example.com/hero.png", alt: "Hero")
    end

    it "maps draft mode to a draft status" do
      signed_post(publish_body(status: "draft"))
      expect(last_response.status).to eq(200)
      expect(JSON.parse(last_response.body)).to include("status" => "draft")
      expect(store.calls.fetch(0)[:mode]).to eq(:draft)
    end
  end

  # Regression: both bundled stores return a root-relative URL by default, and
  # before 0.1.1 the handler passed it straight through. Rankwise stored it
  # verbatim and rendered it as a bare href, so "View published" resolved
  # against the Rankwise dashboard and 404'd instead of opening the site.
  describe "published URL absolutization" do
    it "resolves a root-relative store URL against the request host" do
      signed_post(publish_body)
      expect(JSON.parse(last_response.body)["url"])
        .to eq("http://example.org/articles/demo")
    end

    it "leaves an absolute store URL untouched" do
      @app = described_class.new(
        content_store: CapturingStore.new(
          result: { id: "row-1", url: "https://cdn.example.com/p/demo" }
        ),
        api_key: api_key,
        shared_secret: shared_secret
      )
      signed_post(publish_body)
      expect(JSON.parse(last_response.body)["url"])
        .to eq("https://cdn.example.com/p/demo")
    end

    it "honors proxy headers so a proxied app does not link to its internal host" do
      header "X-Forwarded-Proto", "https"
      header "X-Forwarded-Host", "debriefing.io"
      signed_post(publish_body)
      expect(JSON.parse(last_response.body)["url"])
        .to eq("https://debriefing.io/articles/demo")
    end

    it "takes only the first hop of a comma-joined proxy chain" do
      header "X-Forwarded-Proto", "https, http"
      header "X-Forwarded-Host", "debriefing.io, internal.lan"
      signed_post(publish_body)
      expect(JSON.parse(last_response.body)["url"])
        .to eq("https://debriefing.io/articles/demo")
    end

    it "keeps the store's URL when it cannot be resolved" do
      @app = described_class.new(
        content_store: CapturingStore.new(
          result: { id: "row-1", url: "not a url" }
        ),
        api_key: api_key,
        shared_secret: shared_secret
      )
      signed_post(publish_body)
      expect(last_response.status).to eq(200)
      expect(JSON.parse(last_response.body)["url"]).to eq("not a url")
    end
  end

  describe "auth failures (403 before any store write)" do
    it "rejects a tampered signature" do
      raw = publish_body.to_json
      header "X-Rankwise-Api-Key", api_key
      header "X-Rankwise-Signature", "deadbeef"
      header "Content-Type", "application/json"
      post "/articles", raw

      expect(last_response.status).to eq(403)
      expect(store.calls).to be_empty
    end

    it "rejects a wrong api key" do
      signed_post(publish_body, key: "wrong-key")
      expect(last_response.status).to eq(403)
      expect(store.calls).to be_empty
    end

    it "rejects missing signature headers" do
      post "/articles", publish_body.to_json
      expect(last_response.status).to eq(403)
    end

    it "returns not_configured when no credentials are available" do
      @app = described_class.new(content_store: store) # no creds, no ENV
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("RANKWISE_API_KEY").and_return(nil)
      allow(ENV).to receive(:[]).with("RANKWISE_SHARED_SECRET").and_return(nil)

      raw = publish_body.to_json
      header "X-Rankwise-Api-Key", "x"
      header "X-Rankwise-Signature", sign(raw)
      post "/articles", raw

      expect(last_response.status).to eq(403)
      expect(JSON.parse(last_response.body)).to include("error" => "not_configured")
    end
  end

  describe "replay + protocol" do
    it "rejects a stale sentAt as a replay" do
      body = publish_body
      body["meta"] = { "sentAt" => (Time.now - 3600).utc.iso8601, "protocol" => 1 }
      signed_post(body)
      expect(last_response.status).to eq(403)
      expect(JSON.parse(last_response.body)).to include("error" => "replay_rejected")
      expect(store.calls).to be_empty
    end

    it "rejects a missing sentAt as a replay" do
      body = publish_body
      body["meta"] = { "protocol" => 1 }
      signed_post(body)
      expect(last_response.status).to eq(403)
      expect(JSON.parse(last_response.body)).to include("error" => "replay_rejected")
    end

    it "rejects an unsupported protocol" do
      signed_post(publish_body(status: "publish").merge("meta" => fresh_meta(protocol: 99)))
      expect(last_response.status).to eq(400)
      expect(JSON.parse(last_response.body)).to include("error" => "unsupported_protocol")
    end
  end

  describe "payload validation" do
    it "rejects invalid JSON with 400" do
      raw = "not json"
      header "X-Rankwise-Api-Key", api_key
      header "X-Rankwise-Signature", sign(raw)
      post "/articles", raw
      expect(last_response.status).to eq(400)
    end

    it "rejects a missing article field with 400" do
      body = publish_body(overrides: { "title" => "" })
      signed_post(body)
      expect(last_response.status).to eq(400)
      expect(JSON.parse(last_response.body)).to include("error" => "invalid_payload")
      expect(store.calls).to be_empty
    end

    it "rejects an unknown settings.status with 400" do
      signed_post(publish_body(status: "archived"))
      expect(last_response.status).to eq(400)
    end

    {
      "a meta description" => [
        { "metaDescription" => "" },
        "article.metaDescription must be a non-empty string"
      ],
      "a hero image" => [
        { "heroImage" => nil },
        "published articles require article.heroImage"
      ],
      "hero image alt text" => [
        { "heroImage" => { "url" => "https://cdn.example.com/hero.png", "alt" => "" } },
        "published articles require article.heroImage.alt"
      ],
      "body HTML without an h1" => [
        { "html" => "<h1>Duplicate page heading</h1><p>Body</p>" },
        "article.html must not contain an h1"
      ]
    }.each do |requirement, (overrides, message)|
      it "requires #{requirement} before publishing" do
        signed_post(publish_body(overrides: overrides))

        expect(last_response.status).to eq(400)
        expect(JSON.parse(last_response.body)).to include(
          "error" => "invalid_payload", "message" => message
        )
        expect(store.calls).to be_empty
      end
    end

    it "allows incomplete SEO fields while saving a draft" do
      signed_post(
        publish_body(
          status: "draft",
          overrides: { "metaDescription" => "", "heroImage" => nil }
        )
      )

      expect(last_response.status).to eq(200)
      expect(store.calls.fetch(0)[:mode]).to eq(:draft)
    end
  end

  describe "store failures" do
    it "returns 500 store_error when the store raises" do
      @app = described_class.new(
        content_store: CapturingStore.new(error: RuntimeError.new("db down")),
        api_key: api_key,
        shared_secret: shared_secret
      )
      signed_post(publish_body)
      expect(last_response.status).to eq(500)
      expect(JSON.parse(last_response.body)).to include(
        "error" => "store_error", "message" => "db down"
      )
    end

    it "returns 500 when the store result is missing id/url" do
      @app = described_class.new(
        content_store: CapturingStore.new(result: { id: "x" }),
        api_key: api_key,
        shared_secret: shared_secret
      )
      signed_post(publish_body)
      expect(last_response.status).to eq(500)
    end
  end

  describe "routing" do
    it "returns 404 for an unknown op" do
      signed_post(publish_body, path: "/nope")
      expect(last_response.status).to eq(404)
    end
  end
end
