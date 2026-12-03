# frozen_string_literal: true

module Shipping
  PackageShipped = Class.new(RubyEventStore::Event)
  PackageDelivered = Class.new(RubyEventStore::Event)
end
