# frozen_string_literal: true

module Rankwise
  # Keep VERSION in sync with the gemspec. PROTOCOL_VERSION pins the wire
  # contract shared with the Rankwise server (lib/self-host/client.ts) and the
  # @rankwise/next package — bump it only on a breaking wire change.
  VERSION = "0.1.0"
  PROTOCOL_VERSION = 1
  PACKAGE_NAME = "rankwise-rails"
end
