# rankwise-rails

Receive HMAC-signed article publishes from [Rankwise](https://tryrankwise.com)
in any Rack app (Rails, Sinatra, Hanami). The Ruby counterpart of the
`@rankwise/next` package: a drop-in Rack receiver plus a pluggable
`ContentStore` and a connect CLI.

- **Zero required config beyond Rack.** ActiveRecord/Rails are optional.
- **Secure by construction.** Every publish is HMAC-SHA256 verified over the
  raw request body (constant-time), with replay protection, before your store
  ever sees it.
- **Works anywhere.** It's a plain Rack app, so it mounts in Rails, Sinatra,
  Hanami, or a bare `config.ru`.

## Install

```bash
bundle add rankwise-rails
```

## Quick start (Rails, database-backed)

```bash
rails g rankwise:install   # scaffolds a RankwiseArticle model + migration + initializer
rails db:migrate
```

```ruby
# config/routes.rb
mount Rankwise::Rack.new(
  content_store: Rankwise::Stores::ActiveRecord.new
), at: "/api/rankwise"
```

Then connect it to your Rankwise workspace:

```bash
# Copy the connect command from Rankwise -> Integrations -> Ruby on Rails
bundle exec rankwise-rails connect <token> --site-url https://your-site.com
```

The command prints `RANKWISE_API_KEY` and `RANKWISE_SHARED_SECRET`. Add both to
your deployment's environment and redeploy (rotation is a redeploy with new
values). Back in Rankwise, "Check connection now" flips the integration to
Connected.

## Static sites (Bridgetown, Jekyll, Middleman)

```ruby
run Rankwise::Rack.new(
  content_store: Rankwise::Stores::FilesystemMarkdown.new("content/articles",
                                                          url_prefix: "/articles")
)
```

Writes `<slug>.md` (YAML frontmatter + the article HTML), upserting by article
id via a small `.rankwise-index.json`.

## Bring your own store

A `ContentStore` is any object responding to `put(article, mode:) -> { id:, url: }`:

```ruby
class MyStore
  def put(article, mode:)
    post = Post.find_or_initialize_by(external_id: article.id) # upsert by article.id
    post.update!(
      title: article.title,
      slug: article.slug,
      body: article.html,               # sanitized upstream; trusted only after HMAC verify
      published: mode == :publish
    )
    { id: post.id.to_s, url: post_url(post) }
  end
end
```

Contract:

- **Upsert by `article.id`** (a republish carries the same id and must update in
  place, never duplicate).
- `mode: :publish` makes the article live; `mode: :draft` stores it hidden.
- **Raise on failure** (the handler responds `500 { "error": "store_error" }`).
  Never fake success.

`article` exposes `id`, `title`, `slug`, `html`, `meta_description`, `outline`,
`keyword`, `source_citations`, `hero_image`, and `jsonld` (schema.org Article
JSON-LD, ready to embed).

## Configuration

Credentials default to the `RANKWISE_API_KEY` / `RANKWISE_SHARED_SECRET` env
vars, read per request. You can also set defaults globally:

```ruby
Rankwise.configure do |config|
  config.content_store    = Rankwise::Stores::ActiveRecord.new
  config.replay_tolerance = 600 # seconds of allowed clock skew (default 600)
end

# then mount with no args — it uses the configured store:
mount Rankwise::Rack.new, at: "/api/rankwise"
```

## Endpoints

Mounted at `/api/rankwise`:

- `GET  /api/rankwise/health` — unauthenticated liveness/version check.
- `POST /api/rankwise/articles` — signed validate ping + publishes.

## Wire contract (protocol 1)

Signed requests carry `X-Rankwise-Api-Key` and
`X-Rankwise-Signature` (hex HMAC-SHA256 of the raw body with your shared
secret). The handler reads the raw body before parsing, verifies with a
constant-time compare, returns 403 before any payload validation, and rejects
requests whose `meta.sentAt` is outside the replay window.

## License

Ships as part of the Rankwise project. A license will be finalized before the
gem is published to RubyGems.
