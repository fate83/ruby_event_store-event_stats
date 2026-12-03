# frozen_string_literal: true

require_relative "test_helper"

class RollupTest < Minitest::Test
  include EventStatsTestHelpers

  def setup
    clean_tables
    @rollup = RubyEventStore::EventStats::Rollup.new(clock: clock)
  end

  def test_counts_events_per_utc_day_and_type
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 0, 0, 0), 2)
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 23, 59, 59), 1)
    insert_events("OrderPaid", Time.utc(2026, 3, 1, 10), 1)
    insert_events("OrderPlaced", Time.utc(2026, 3, 2, 0, 0, 0), 4)

    @rollup.call(from: Date.new(2026, 3, 1), to: Date.new(2026, 3, 3))

    assert_equal(
      [
        [Date.new(2026, 3, 1), "OrderPaid", 1],
        [Date.new(2026, 3, 1), "OrderPlaced", 3],
        [Date.new(2026, 3, 2), "OrderPlaced", 4],
      ],
      stats_rows,
    )
  end

  def test_running_twice_does_not_double_count
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 10), 3)

    2.times { @rollup.call(from: Date.new(2026, 3, 1), to: Date.new(2026, 3, 2)) }

    assert_equal([[Date.new(2026, 3, 1), "OrderPlaced", 3]], stats_rows)
  end

  def test_recomputing_picks_up_new_events_and_removes_stale_rows
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 10), 1)
    @rollup.call(from: Date.new(2026, 3, 1), to: Date.new(2026, 3, 2))
    connection.execute("DELETE FROM event_store_events")
    insert_events("OrderPaid", Time.utc(2026, 3, 1, 11), 2)

    @rollup.call(from: Date.new(2026, 3, 1), to: Date.new(2026, 3, 2))

    assert_equal([[Date.new(2026, 3, 1), "OrderPaid", 2]], stats_rows)
  end

  def test_leaves_days_outside_the_range_alone
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 10), 1)
    insert_events("OrderPlaced", Time.utc(2026, 3, 5, 10), 1)
    @rollup.call(from: Date.new(2026, 3, 1), to: Date.new(2026, 3, 6))
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 11), 5)

    @rollup.call(from: Date.new(2026, 3, 5), to: Date.new(2026, 3, 6))

    assert_equal([[Date.new(2026, 3, 1), "OrderPlaced", 1], [Date.new(2026, 3, 5), "OrderPlaced", 1]], stats_rows)
  end

  def test_works_in_chunks_and_reports_progress
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 10), 1)
    insert_events("OrderPlaced", Time.utc(2026, 3, 9, 10), 1)
    chunks = []

    count = @rollup.call(from: Date.new(2026, 3, 1), to: Date.new(2026, 3, 11), chunk_days: 4) { |from, to| chunks << [from, to] }

    assert_equal(3, count)
    assert_equal(
      [
        [Date.new(2026, 3, 1), Date.new(2026, 3, 5)],
        [Date.new(2026, 3, 5), Date.new(2026, 3, 9)],
        [Date.new(2026, 3, 9), Date.new(2026, 3, 11)],
      ],
      chunks,
    )
    assert_equal(2, stats_rows.size)
  end

  def test_backfill_starts_at_the_first_event_and_ends_today
    insert_events("OrderPlaced", Time.utc(2026, 2, 20, 10), 1)
    insert_events("OrderPlaced", NOW, 2)
    chunks = []

    @rollup.backfill(chunk_days: 30) { |from, to| chunks << [from, to] }

    assert_equal([[Date.new(2026, 2, 20), Date.new(2026, 3, 16)]], chunks)
    assert_equal([[Date.new(2026, 2, 20), "OrderPlaced", 1], [Date.new(2026, 3, 15), "OrderPlaced", 2]], stats_rows)
  end

  def test_backfill_since_a_date_skips_older_days_and_keeps_their_rows
    insert_events("OrderPlaced", Time.utc(2026, 1, 10, 10), 1)
    insert_events("OrderPlaced", Time.utc(2026, 3, 10, 10), 2)
    @rollup.call(from: Date.new(2026, 1, 10), to: Date.new(2026, 1, 11))
    insert_events("OrderPlaced", Time.utc(2026, 1, 10, 11), 5) # not picked up: before `since`
    chunks = []

    @rollup.backfill(since: Date.new(2026, 3, 1), chunk_days: 30) { |from, to| chunks << [from, to] }

    assert_equal([[Date.new(2026, 3, 1), Date.new(2026, 3, 16)]], chunks)
    assert_equal([[Date.new(2026, 1, 10), "OrderPlaced", 1], [Date.new(2026, 3, 10), "OrderPlaced", 2]], stats_rows)
  end

  def test_backfill_since_before_the_first_event_starts_at_the_first_event
    insert_events("OrderPlaced", Time.utc(2026, 3, 10, 10), 1)
    chunks = []

    @rollup.backfill(since: Date.new(2020, 1, 1), chunk_days: 30) { |from, to| chunks << [from, to] }

    assert_equal([[Date.new(2026, 3, 10), Date.new(2026, 3, 16)]], chunks)
  end

  def test_backfill_since_a_future_date_does_nothing
    insert_events("OrderPlaced", Time.utc(2026, 3, 10, 10), 1)

    assert_equal(0, @rollup.backfill(since: Date.new(2026, 4, 1)))
    assert_empty(stats_rows)
  end

  def test_backfill_of_an_empty_store_does_nothing
    assert_equal(0, @rollup.backfill)
    assert_empty(stats_rows)
  end

  def test_refresh_recomputes_the_last_days_including_today
    insert_events("OrderPlaced", Time.utc(2026, 3, 13, 10), 1)
    insert_events("OrderPlaced", Time.utc(2026, 3, 14, 10), 1)
    insert_events("OrderPlaced", Time.utc(2026, 3, 15, 10), 1)

    @rollup.refresh(days: 2)

    assert_equal([[Date.new(2026, 3, 14), "OrderPlaced", 1], [Date.new(2026, 3, 15), "OrderPlaced", 1]], stats_rows)
  end

  def test_rejects_invalid_arguments
    assert_raises(ArgumentError) { @rollup.refresh(days: 0) }
    assert_raises(ArgumentError) { @rollup.call(from: Date.new(2026, 3, 1), to: Date.new(2026, 3, 2), chunk_days: 0) }
  end

  def test_uses_custom_table_names
    connection.create_table(:custom_stats, force: true) do |t|
      t.date :day, null: false
      t.string :event_type, null: false
      t.bigint :event_count, null: false
    end
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 10), 2)
    tables = RubyEventStore::EventStats::Tables.new(stats_table: "custom_stats")

    RubyEventStore::EventStats::Rollup.new(tables: tables, clock: clock).call(from: Date.new(2026, 3, 1), to: Date.new(2026, 3, 2))

    assert_equal([["OrderPlaced", 2]], connection.select_rows("SELECT event_type, event_count FROM custom_stats"))
    assert_empty(stats_rows)
  ensure
    connection.drop_table(:custom_stats, if_exists: true)
  end
end
