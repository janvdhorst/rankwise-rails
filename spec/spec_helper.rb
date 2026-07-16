# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

require "json"
require "openssl"
require "time"
require "rankwise"

RSpec.configure do |config|
  config.expect_with(:rspec) { |c| c.syntax = :expect }
  config.disable_monkey_patching!
  config.order = :random

  config.after do
    Rankwise.reset_configuration!
  end
end

# A minimal in-memory ContentStore used across specs.
class CapturingStore
  attr_reader :calls

  def initialize(result: { id: "stored-1", url: "/articles/stored" }, error: nil)
    @calls = []
    @result = result
    @error = error
  end

  def put(article, mode:)
    @calls << { article: article, mode: mode }
    raise @error if @error

    @result
  end
end

FIXTURE_PATH = File.expand_path("fixtures/protocol_v1.json", __dir__)

def load_protocol_fixture
  JSON.parse(File.read(FIXTURE_PATH))
end
