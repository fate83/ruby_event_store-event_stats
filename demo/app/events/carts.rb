# frozen_string_literal: true

module Carts
  ItemAddedToCart = Class.new(RubyEventStore::Event)
  ItemRemovedFromCart = Class.new(RubyEventStore::Event)
end
