# frozen_string_literal: true

require "json"
require "openssl"
require "time"
require "uri"
require "rack/utils"

require_relative "version"
require_relative "article"
require_relative "configuration"

module Rankwise
  # The Rack application that receives HMAC-signed article publishes from
  # Rankwise. Mount it wherever you like; it routes on the last path segment.
  #
  #   # config/routes.rb (Rails)
  #   mount Rankwise::Rack.new(
  #     content_store: Rankwise::Stores::ActiveRecord.new
  #   ), at: "/api/rankwise"
  #
  #   # config.ru (any Rack app)
  #   run Rankwise::Rack.new(content_store: MyStore.new)
  #
  # Wire contract (protocol 1):
  # - signed requests carry `X-Rankwise-Api-Key` + `X-Rankwise-Signature`
  #   (hex HMAC-SHA256 of the RAW request body with the shared secret)
  # - the raw body is read BEFORE JSON parsing; auth failures return 403 before
  #   any payload validation
  # - every signed body carries `meta: { sentAt, protocol: 1 }`; skew beyond
  #   `replay_tolerance` (default 10 min) is rejected with 403
  class Rack
    ARTICLES_SEGMENT = "articles"
    HEALTH_SEGMENT = "health"

    def initialize(content_store: nil, api_key: nil, shared_secret: nil,
                   replay_tolerance: nil, require_seo_fields: nil)
      @content_store = content_store
      @api_key = api_key
      @shared_secret = shared_secret
      @replay_tolerance = replay_tolerance
      @require_seo_fields = require_seo_fields
    end

    def call(env)
      method = env["REQUEST_METHOD"]
      segment = last_path_segment(env["PATH_INFO"])

      if method == "GET" && segment == HEALTH_SEGMENT
        return json(200, ok: true, package: PACKAGE_NAME, version: VERSION,
                         protocol: PROTOCOL_VERSION)
      end

      return json(404, error: "unknown_op") unless method == "POST" &&
                                                    segment == ARTICLES_SEGMENT

      handle_articles(env)
    end

    private

    # ---- routing/util --------------------------------------------------------

    def last_path_segment(path)
      return "" if path.nil?

      path.split("/").reject(&:empty?).last || ""
    end

    def json(status, body)
      [status, { "content-type" => "application/json" }, [body.to_json]]
    end

    # Constant-time compare; a length mismatch short-circuits (leaks only
    # length), mirroring the Rankwise server's safeEqual.
    def secure_compare(a, b)
      return false unless a.is_a?(String) && b.is_a?(String)
      return false unless a.bytesize == b.bytesize

      ::Rack::Utils.secure_compare(a, b)
    end

    def content_store
      @content_store || Rankwise.configuration.content_store
    end

    def replay_tolerance
      @replay_tolerance || Rankwise.configuration.replay_tolerance || 600
    end

    def require_seo_fields?
      return @require_seo_fields unless @require_seo_fields.nil?

      Rankwise.configuration.require_seo_fields
    end

    # Resolved per request so env vars set after boot (or rotated between
    # deploys) are picked up without special handling.
    def resolve_credentials
      api_key = @api_key || Rankwise.configuration.api_key ||
                ENV["RANKWISE_API_KEY"]
      shared_secret = @shared_secret || Rankwise.configuration.shared_secret ||
                      ENV["RANKWISE_SHARED_SECRET"]
      return nil if api_key.nil? || api_key.empty?
      return nil if shared_secret.nil? || shared_secret.empty?

      [api_key, shared_secret]
    end

    # ---- POST /articles ------------------------------------------------------

    def handle_articles(env)
      # Raw body first: the signature is over the exact bytes on the wire.
      raw_body = read_raw_body(env)

      credentials = resolve_credentials
      unless credentials
        return json(403, error: "not_configured",
                         message: "RANKWISE_API_KEY / RANKWISE_SHARED_SECRET " \
                                  "are not set on this deployment")
      end
      api_key, shared_secret = credentials

      api_key_header = env["HTTP_X_RANKWISE_API_KEY"]
      signature_header = env["HTTP_X_RANKWISE_SIGNATURE"]
      unless api_key_header && signature_header &&
             secure_compare(api_key_header, api_key)
        return json(403, error: "unauthorized")
      end

      expected = OpenSSL::HMAC.hexdigest("SHA256", shared_secret, raw_body)
      return json(403, error: "unauthorized") unless secure_compare(
        signature_header, expected
      )

      body = parse_json(raw_body)
      if body == :invalid
        return json(400, error: "invalid_payload",
                         message: "Body is not valid JSON")
      end
      unless body.is_a?(Hash)
        return json(400, error: "invalid_payload",
                         message: "Body must be a JSON object")
      end

      meta = body["meta"]
      replay = replay_result(meta)
      return replay if replay

      if body["ping"] == "rankwise_validate"
        return json(200, pong: true, version: VERSION,
                         protocol: PROTOCOL_VERSION)
      end

      parsed = parse_publish_payload(body)
      unless parsed[:ok]
        return json(400, error: "invalid_payload", message: parsed[:message])
      end

      store_article(parsed[:article], parsed[:mode], env)
    end

    def read_raw_body(env)
      input = env["rack.input"]
      return "" unless input

      body = input.read || ""
      input.rewind if input.respond_to?(:rewind)
      body
    end

    def parse_json(raw)
      JSON.parse(raw)
    rescue JSON::ParserError
      :invalid
    end

    # Mirrors the TS handler: a missing/unparseable sentAt or excessive skew is
    # a replay rejection (403); a wrong/absent protocol is 400.
    def replay_result(meta)
      sent_at = parse_sent_at(meta)
      if sent_at.nil? || (Time.now - sent_at).abs > replay_tolerance
        return json(403, error: "replay_rejected")
      end

      unless meta.is_a?(Hash) && meta["protocol"] == PROTOCOL_VERSION
        return json(400, error: "unsupported_protocol",
                         message: "This handler speaks protocol " \
                                  "#{PROTOCOL_VERSION}")
      end

      nil
    end

    def parse_sent_at(meta)
      return nil unless meta.is_a?(Hash)

      value = meta["sentAt"]
      return nil unless value.is_a?(String)

      Time.iso8601(value)
    rescue ArgumentError
      nil
    end

    def store_article(article, mode, env)
      store = content_store
      unless store
        return json(500, error: "store_error",
                         message: "No content_store configured")
      end

      result =
        begin
          store.put(article, mode: mode)
        rescue StandardError => e
          return json(500, error: "store_error", message: e.message)
        end

      id = result.is_a?(Hash) ? (result[:id] || result["id"]) : nil
      url = result.is_a?(Hash) ? (result[:url] || result["url"]) : nil
      unless id.is_a?(String) && url.is_a?(String)
        return json(500, error: "store_error",
                         message: "ContentStore#put returned an invalid result")
      end

      json(200, id: id, url: absolutize_url(url, env),
                status: mode == :publish ? "published" : "draft")
    end

    # A ContentStore only knows paths, not the origin it is served from, so both
    # bundled stores return a root-relative URL by default (Stores::ActiveRecord
    # -> "/articles/:slug", Stores::FilesystemMarkdown -> url_prefix "/"). The
    # wire contract promises Rankwise a URL it can link to, and a relative one
    # resolves against RANKWISE's dashboard instead of this site: the customer's
    # "View published" link 404s, and search-console/citation attribution keyed
    # on that URL silently never matches.
    #
    # The handler is the first place that knows the answer, because the request
    # carries it. Absolutize here so every store — including a custom one — is
    # correct without having to be told the site's own address. A store that
    # already returns an absolute URL (a CDN, a separate blog host) is passed
    # through untouched.
    def absolutize_url(url, env)
      base = request_base_url(env)
      return url unless base

      URI.join(base, url).to_s
    rescue URI::Error, ArgumentError
      # Never fail a publish that already succeeded over a URL we cannot parse;
      # returning it unchanged is exactly the pre-0.1.1 behaviour.
      url
    end

    # Prefer the proxy headers: a Rails app behind nginx/Heroku/Fly sees the
    # internal scheme and host in rack.url_scheme/HTTP_HOST, and linking to
    # "http://10.0.0.3:3000/..." would be worse than the relative path we are
    # fixing. Only the first value of a comma-joined header chain is ours.
    def request_base_url(env)
      scheme = first_header_value(
        env["HTTP_X_FORWARDED_PROTO"] || env["rack.url_scheme"] || "http"
      )
      host = first_header_value(
        env["HTTP_X_FORWARDED_HOST"] || env["HTTP_HOST"] || env["SERVER_NAME"]
      )
      return nil if scheme.empty? || host.empty?

      "#{scheme}://#{host}"
    end

    def first_header_value(value)
      value.to_s.split(",").first.to_s.strip
    end

    # ---- payload validation (mirrors parsePublishPayload) --------------------

    def parse_publish_payload(body)
      article = body["article"]
      return err("article must be an object") unless article.is_a?(Hash)

      %w[id title slug].each do |key|
        unless non_empty_string?(article[key])
          return err("article.#{key} must be a non-empty string")
        end
      end
      %w[html metaDescription].each do |key|
        return err("article.#{key} must be a string") unless article[key].is_a?(String)
      end
      unless article["keyword"].nil? || article["keyword"].is_a?(String)
        return err("article.keyword must be a string")
      end
      unless article["sourceCitations"].nil? ||
             article["sourceCitations"].is_a?(Array)
        return err("article.sourceCitations must be an array")
      end
      unless article["jsonld"].nil? || article["jsonld"].is_a?(Hash)
        return err("article.jsonld must be an object")
      end

      hero = parse_hero_image(article["heroImage"])
      return err("article.heroImage must be { url, alt, width?, height? }") if hero == :invalid

      settings = body["settings"]
      status = settings.is_a?(Hash) ? settings["status"] : nil
      unless %w[draft publish].include?(status)
        return err('settings.status must be "draft" or "publish"')
      end
      if status == "publish" && require_seo_fields?
        return err("article.metaDescription must be a non-empty string") unless non_empty_string?(article["metaDescription"])
        return err("published articles require article.heroImage") if hero.nil?
        return err("published articles require article.heroImage.alt") unless non_empty_string?(hero[:alt])
        return err("article.html must not contain an h1") if article["html"].match?(%r{<h1(?:\s|>)}i)
      end

      {
        ok: true,
        mode: status.to_sym,
        article: Article.new(
          id: article["id"],
          title: article["title"],
          slug: article["slug"],
          html: article["html"],
          meta_description: article["metaDescription"],
          outline: article["outline"],
          keyword: article["keyword"].is_a?(String) ? article["keyword"] : nil,
          source_citations: article["sourceCitations"],
          hero_image: hero,
          jsonld: article["jsonld"].is_a?(Hash) ? article["jsonld"] : nil
        )
      }
    end

    def parse_hero_image(value)
      return nil if value.nil?
      return :invalid unless value.is_a?(Hash)
      return :invalid unless non_empty_string?(value["url"])
      # alt is optional on the wire.
      if !value["alt"].nil? && !value["alt"].is_a?(String)
        return :invalid
      end

      hero = { url: value["url"] }
      hero[:alt] = value["alt"] if value["alt"].is_a?(String)
      %w[width height].each do |key|
        dimension = value[key]
        next if dimension.nil?
        return :invalid unless dimension.is_a?(Numeric) && dimension.finite?

        hero[key.to_sym] = dimension
      end
      hero
    end

    def non_empty_string?(value)
      value.is_a?(String) && !value.strip.empty?
    end

    def err(message)
      { ok: false, message: message }
    end
  end
end
