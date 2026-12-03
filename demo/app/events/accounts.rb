# frozen_string_literal: true

module Accounts
  CustomerRegistered = Class.new(RubyEventStore::Event)
  CustomerLoggedIn = Class.new(RubyEventStore::Event)
end
