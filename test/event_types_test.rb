# frozen_string_literal: true

require_relative "test_helper"

class EventTypesTest < Minitest::Test
  module Sample
    Base = Class.new(RubyEventStore::Event)
    class Placed < Base; end
    class Paid < Placed; end
  end

  def test_lists_named_descendants_recursively
    types = RubyEventStore::EventStats::EventTypes.from_classes(Sample::Base)

    assert_equal(["EventTypesTest::Sample::Paid", "EventTypesTest::Sample::Placed"], types)
  end

  def test_skips_anonymous_classes
    Class.new(Sample::Base)

    refute_includes(RubyEventStore::EventStats::EventTypes.from_classes(Sample::Base), nil)
  end
end
