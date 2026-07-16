# frozen_string_literal: true

require "stringio"

# The shared fixture (spec/fixtures/protocol_v1.json) pins the cross-language
# wire contract: the TypeScript client (lib/self-host/client.ts, asserted by a
# Vitest test) and this gem MUST produce the same HMAC signature over the same
# raw body. If this drifts, the two implementations no longer speak protocol 1.
RSpec.describe "self-host protocol v1 fixture" do
  let(:fixture) { load_protocol_fixture }

  it "signs the canonical raw body to the fixture signature" do
    computed = OpenSSL::HMAC.hexdigest(
      "SHA256", fixture["sharedSecret"], fixture["rawBody"]
    )
    expect(computed).to eq(fixture["signature"])
  end

  it "declares protocol 1" do
    expect(fixture["protocol"]).to eq(Rankwise::PROTOCOL_VERSION)
  end

  it "is accepted by Rankwise::Rack with the fixture credentials + signature" do
    store = CapturingStore.new(result: { id: "row-9", url: "/articles/x" })
    app = Rankwise::Rack.new(
      content_store: store,
      api_key: fixture["apiKey"],
      shared_secret: fixture["sharedSecret"],
      # The fixture sentAt is fixed, so disable the replay window for this test;
      # replay behavior is covered in rack_spec with live timestamps.
      replay_tolerance: 10**12
    )

    status, _headers, body = app.call(
      "REQUEST_METHOD" => "POST",
      "PATH_INFO" => "/articles",
      "HTTP_X_RANKWISE_API_KEY" => fixture["apiKey"],
      "HTTP_X_RANKWISE_SIGNATURE" => fixture["signature"],
      "rack.input" => StringIO.new(fixture["rawBody"])
    )

    expect(status).to eq(200)
    expect(JSON.parse(body.first)).to include("status" => "published")
    expect(store.calls.fetch(0)[:article].id).to eq("11111111-2222-3333-4444-555555555555")
  end
end
