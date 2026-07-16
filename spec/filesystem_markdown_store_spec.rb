# frozen_string_literal: true

require "tmpdir"

RSpec.describe Rankwise::Stores::FilesystemMarkdown do
  around do |example|
    Dir.mktmpdir do |dir|
      @dir = dir
      example.run
    end
  end

  def article(slug: "my-post", id: "id-1")
    Rankwise::Article.new(
      id: id, title: "My Post", slug: slug,
      html: "<p>Hello</p>", meta_description: "Desc"
    )
  end

  it "writes <slug>.md with frontmatter and the html body" do
    result = described_class.new(@dir).put(article, mode: :publish)

    path = File.join(@dir, "my-post.md")
    expect(File).to exist(path)
    contents = File.read(path)
    expect(contents).to include("title: \"My Post\"")
    expect(contents).to include("rankwise_id: \"id-1\"")
    expect(contents).to include("draft: false")
    expect(contents).to include("<p>Hello</p>")
    expect(result).to eq(id: "id-1", url: "/my-post")
  end

  it "marks drafts as draft: true" do
    described_class.new(@dir).put(article, mode: :draft)
    expect(File.read(File.join(@dir, "my-post.md"))).to include("draft: true")
  end

  it "upserts by id and removes the old file when the slug changes" do
    store = described_class.new(@dir)
    store.put(article(slug: "old-slug"), mode: :publish)
    store.put(article(slug: "new-slug"), mode: :publish)

    expect(File).not_to exist(File.join(@dir, "old-slug.md"))
    expect(File).to exist(File.join(@dir, "new-slug.md"))

    index = JSON.parse(File.read(File.join(@dir, ".rankwise-index.json")))
    expect(index).to eq("id-1" => "new-slug")
  end

  it "honors a url_prefix" do
    result = described_class.new(@dir, url_prefix: "https://example.com/blog")
                            .put(article, mode: :publish)
    expect(result[:url]).to eq("https://example.com/blog/my-post")
  end

  it "rejects an unsafe slug" do
    expect do
      described_class.new(@dir).put(article(slug: "../escape"), mode: :publish)
    end.to raise_error(ArgumentError, /unsafe slug/)
  end
end
