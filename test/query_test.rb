# frozen_string_literal: true

require_relative "test_helper"

class QueryTest < Minitest::Test
  include EventStatsTestHelpers

  def setup
    clean_tables
    @query = RubyEventStore::EventStats::Query.new
    insert_events("OrderPlaced", Time.utc(2026, 1, 10, 10), 4)
    insert_events("OrderPlaced", Time.utc(2026, 3, 10, 10), 2)
    insert_events("OrderPaid", Time.utc(2026, 3, 11, 10), 3)
    insert_events("LegacyEvent", Time.utc(2026, 1, 12, 10), 1)
    RubyEventStore::EventStats::Rollup.new(clock: clock).backfill
  end

  def test_coverage
    assert_equal([Date.new(2026, 1, 10), Date.new(2026, 3, 11)], @query.coverage)
  end

  def test_coverage_of_an_empty_rollup
    clean_tables

    assert_nil(@query.coverage)
  end

  def test_counts_by_type_compares_with_the_previous_period
    rows = @query.counts_by_type(from: Date.new(2026, 3, 1), to: Date.new(2026, 4, 1))
    # The previous period is the 31 days before March 1st: Jan 29 .. Feb 28.
    assert_equal(
      [
        RubyEventStore::EventStats::Query::TypeCount.new(event_type: "OrderPaid", count: 3, previous_count: 0),
        RubyEventStore::EventStats::Query::TypeCount.new(event_type: "OrderPlaced", count: 2, previous_count: 0),
      ],
      rows,
    )

    rows = @query.counts_by_type(from: Date.new(2026, 2, 1), to: Date.new(2026, 4, 1))
    assert_equal(%w[OrderPaid OrderPlaced LegacyEvent], rows.map(&:event_type))
    assert_equal([[3, 0], [2, 4], [0, 1]], rows.map { [_1.count, _1.previous_count] })
  end

  def test_counts_by_type_without_comparison
    rows = @query.counts_by_type(from: Date.new(2026, 1, 1), to: Date.new(2026, 4, 1), compare: false)

    assert_equal([["OrderPlaced", 6, nil], ["OrderPaid", 3, nil], ["LegacyEvent", 1, nil]], rows.map(&:to_h).map(&:values))
  end

  def test_totals_by_type
    assert_equal(
      [
        ["OrderPlaced", 6, Date.new(2026, 1, 10), Date.new(2026, 3, 10)],
        ["OrderPaid", 3, Date.new(2026, 3, 11), Date.new(2026, 3, 11)],
        ["LegacyEvent", 1, Date.new(2026, 1, 12), Date.new(2026, 1, 12)],
      ],
      @query.totals_by_type.map { |t| [t.event_type, t.count, t.first_seen, t.last_seen] },
    )
  end

  def test_daily_counts
    assert_equal(
      { Date.new(2026, 3, 10) => 2, Date.new(2026, 3, 11) => 3 },
      @query.daily_counts(from: Date.new(2026, 3, 1), to: Date.new(2026, 4, 1)),
    )
    assert_equal(
      { Date.new(2026, 1, 10) => 4, Date.new(2026, 3, 10) => 2 },
      @query.daily_counts(from: Date.new(2026, 1, 1), to: Date.new(2026, 4, 1), event_type: "OrderPlaced"),
    )
  end
end
