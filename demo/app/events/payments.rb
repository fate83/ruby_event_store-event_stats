# frozen_string_literal: true

module Payments
  PaymentAuthorized = Class.new(RubyEventStore::Event)
  PaymentFailed = Class.new(RubyEventStore::Event)
  PaymentCaptured = Class.new(RubyEventStore::Event)
  RefundIssued = Class.new(RubyEventStore::Event)
  # Defined but never published: shows up under "Defined but never published".
  ChargebackReceived = Class.new(RubyEventStore::Event)
end
