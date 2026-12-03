# frozen_string_literal: true

require_relative "test_helper"
require "rake"

class TasksTest < Minitest::Test
  include EventStatsTestHelpers

  TASKS = File.expand_path("../lib/ruby_event_store/event_stats/tasks.rake", __dir__)

  def setup
    clean_tables
    @rake = Rake::Application.new
    Rake.application = @rake
    Rake::Task.define_task(:environment)
    load TASKS
  end

  def teardown
    %w[BACKFILL_PERIOD CHUNK_DAYS].each { |key| ENV.delete(key) }
    Rake.application = Rake::Application.new
  end

  def run_task(name, env = {})
    env.each { |key, value| ENV[key] = value }
    out, = capture_io { @rake[name].invoke }
    out
  end

  def days_ago(days) = Time.now.utc - days * 86_400

  def test_backfill_defaults_to_all_history
    insert_events("OrderPlaced", days_ago(400), 1)
    insert_events("OrderPlaced", days_ago(10), 1)

    out = run_task("event_stats:backfill")

    assert_includes(out, "backfilling all history")
    assert_equal(2, stats_rows.size)
  end

  def test_backfill_period_limits_how_far_back
    insert_events("OrderPlaced", days_ago(400), 1)
    insert_events("OrderPlaced", days_ago(100), 1)
    insert_events("OrderPlaced", days_ago(10), 1)

    out = run_task("event_stats:backfill", "BACKFILL_PERIOD" => "6m", "CHUNK_DAYS" => "60")

    assert_includes(out, "backfilling 6m back, from #{Time.now.utc.to_date << 6}")
    assert_equal([(days_ago(100)).to_date, (days_ago(10)).to_date], stats_rows.map(&:first))
  end

  def test_invalid_backfill_period_fails_before_touching_the_database
    insert_events("OrderPlaced", days_ago(10), 1)

    error = assert_raises(ArgumentError) { run_task("event_stats:backfill", "BACKFILL_PERIOD" => "6 months") }

    assert_includes(error.message, "Invalid backfill period")
    assert_empty(stats_rows)
  end
end
