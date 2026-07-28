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

The gem isn't on RubyGems yet, so install it from GitHub. Bundler clones it for
you (no manual checkout needed):

```ruby
# Gemfile
gem "rankwise-rails", git: "https://github.com/janvdhorst/rankwise-rails.git"
```

```bash
bundle install
```

Recommended: pin a tag or branch, e.g. `git: "...", tag: "v0.1.0"`. If the repo
is private, use the SSH URL (`git@github.com:janvdhorst/rankwise-rails.git`) so
Bundler authenticates with your git key.

Once the gem is published to RubyGems this becomes simply `bundle add rankwise-rails`.

## Quick start (Rails, database-backed)

```bash
rails g rankwise:install   # also installs the public article page + sitemap
rails db:migrate
```

Set the generated site identity in `config/initializers/rankwise.rb`. The
article view uses it for canonical, Open Graph, Twitter, and `BlogPosting`
metadata:

```ruby
config.site_name = "Debriefing"
config.site_url = "https://debriefing.io"
config.publisher_name = "Debriefing"
config.publisher_logo_url = "https://debriefing.io/icon.png"
config.default_social_image_url = "https://debriefing.io/og/default-article.png"
config.require_seo_fields = true
```

The generated page is served at `/articles/:slug`; its sitemap is
`/articles/sitemap.xml`. Ensure the application layout has
`<%= yield :head %>` inside `<head>` (new Rails applications include this).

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

## How articles land on your site (`ContentStore`)

When you click **Publish** in Rankwise, it POSTs the article to your site;
`Rankwise::Rack` verifies it, then calls **one method you write** whose only job
is "save this article, and tell me where it lives." How your site stores content
is entirely up to you.

```
Rankwise  (you click Publish)
    |  HMAC-signed HTTPS POST
    v
Rankwise::Rack   verifies signature + replay + payload   (you write none of this)
    |  calls
    v
your_store.put(article, mode:)   <-- the only code you write
    |  save it however your app stores content
    v
returns { id:, url: }   Rankwise records the id (to update later) and shows the url
```

A `ContentStore` is any object with a `put(article, mode:)` method. Do three
things in it:

1. **Find-or-create by `article.id`.** Rankwise sends the _same_ `article.id`
   every time it (re)publishes that article, so match on it, never blindly
   `create`, or a re-publish (or a retry) makes duplicates.
2. **Copy the fields you want onto your record and save.** `mode == :publish`
   means make it visible; `:draft` means keep it hidden.
3. **Return `{ id:, url: }`**: your record's id (as a string) and the public URL
   it is served at. A root-relative path like `/articles/my-post` is fine: the
   handler resolves it against the request's own scheme and host (honoring
   `X-Forwarded-Proto`/`X-Forwarded-Host`) before answering Rankwise. Return an
   absolute URL only when the page lives somewhere else, e.g. a CDN.

### What's on `article`

| field                                | type         | what it is                                             |
| ------------------------------------ | ------------ | ------------------------------------------------------ |
| `article.id`                         | String       | Rankwise's UUID, your **upsert key**                   |
| `article.title`                      | String       | the headline                                           |
| `article.slug`                       | String       | URL slug, e.g. `how-ai-cites-sources`                  |
| `article.html`                       | String       | the full article body, as HTML                         |
| `article.meta_description`           | String       | SEO description                                        |
| `article.hero_image`                 | Hash or nil  | `{ url:, alt:, width:, height: }`                      |
| `article.jsonld`                     | Hash or nil  | incoming structured data; not rendered automatically  |
| `article.source_citations`           | Array or nil | the sources the article cites                          |
| `article.keyword`, `article.outline` | varies       | extras, usually ignored                                |

### Example: publish into your own `Post` model

```ruby
class RankwisePublisher
  def put(article, mode:)
    # 1. upsert by Rankwise's id (add a `rankwise_id` string column + unique index)
    post = Post.find_or_initialize_by(rankwise_id: article.id)

    # 2. copy the fields onto your record
    post.assign_attributes(
      title:       article.title,
      slug:        article.slug,
      body:        article.html,             # HTML; sanitized by Rankwise, trusted after the HMAC verify
      excerpt:     article.meta_description,
      cover_image: article.hero_image&.dig(:url),
      published:   mode == :publish          # :draft => keep it hidden
    )
    post.save!                               # raises on failure -> handler returns 500 store_error

    # 3. tell Rankwise where it lives
    { id: post.id.to_s, url: Rails.application.routes.url_helpers.post_url(post) }
  end
end
```

Then mount it: `mount Rankwise::Rack.new(content_store: RankwisePublisher.new), at: "/api/rankwise"`.

`article.html` is a complete HTML fragment, so render it with `raw` / `html_safe`
in your view. It is sanitized upstream by Rankwise and only reaches `put` after
the signature is verified.

### The rules

- **Upsert by `article.id`**: a republish updates in place, never duplicates.
- `:publish` = live, `:draft` = saved but hidden.
- **Raise on failure**: the handler responds `500 { "error": "store_error" }` and
  Rankwise marks the publish failed (and can retry). Never fake success.
- **Return `{ id:, url: }`**, both strings. `url` may be root-relative; the
  handler absolutizes it against the incoming request.

**Don't want to write any of this?** `rails g rankwise:install` scaffolds a
`RankwiseArticle` table and wires `Rankwise::Stores::ActiveRecord` (itself a
ContentStore), so articles just land in `rankwise_articles`, served at
`/articles/:slug` with host-owned SEO metadata and a sitemap. Write a custom
store only when you want the articles in your _own_ model.

## Configuration

Credentials default to the `RANKWISE_API_KEY` / `RANKWISE_SHARED_SECRET` env
vars, read per request. You can also set defaults globally:

```ruby
Rankwise.configure do |config|
  config.content_store    = Rankwise::Stores::ActiveRecord.new
  config.replay_tolerance = 600 # seconds of allowed clock skew (default 600)

  config.site_name = "Debriefing"
  config.site_url = "https://debriefing.io"
  config.publisher_name = "Debriefing"
  config.publisher_logo_url = "https://debriefing.io/icon.png"
  config.default_social_image_url = "https://debriefing.io/og/default-article.png"
  config.require_seo_fields = true
end

# then mount with no args (it uses the configured store above):
mount Rankwise::Rack.new, at: "/api/rankwise"
```

## Endpoints

Mounted at `/api/rankwise`:

- `GET  /api/rankwise/health`: unauthenticated liveness/version check.
- `POST /api/rankwise/articles`: signed validate ping + publishes.

## Wire contract (protocol 1)

Signed requests carry `X-Rankwise-Api-Key` and
`X-Rankwise-Signature` (hex HMAC-SHA256 of the raw body with your shared
secret). The handler reads the raw body before parsing, verifies with a
constant-time compare, returns 403 before any payload validation, and rejects
requests whose `meta.sentAt` is outside the replay window.

The Rails installer enables `require_seo_fields`, so published articles must
also include a non-empty meta description, a hero image with non-empty alt
text, and body HTML without an `<h1>` (the generated page owns the single page
heading). Drafts and existing protocol-v1 Rack integrations remain compatible.

## License

Proprietary. See `LICENSE` for the Rankwise Software Licence: you may install
and run this gem on your own systems to connect them to the Rankwise service,
but it is not open source and may not be redistributed. Rankwise Holding UG
(haftungsbeschränkt), Düsseldorf.
