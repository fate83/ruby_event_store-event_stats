# frozen_string_literal: true

module Ordering
  OrderPlaced = Class.new(RubyEventStore::Event)
  OrderCancelled = Class.new(RubyEventStore::Event)
  # Deprecated: replaced by Notifications::EmailSent. The demo stops publishing it halfway.
  OrderConfirmationEmailSent = Class.new(RubyEventStore::Event)
end
