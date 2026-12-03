# frozen_string_literal: true

require_relative "test_helper"

class BackfillPeriodTest < Minitest::Test
  BackfillPeriod = RubyEventStore::EventStats::BackfillPeriod
  TODAY = Date.new(2026, 12, 3)

  def since(value) = BackfillPeriod.parse(value).since(TODAY)

  def test_all_and_blank_mean_no_limit
    assert_nil(since("all"))
    assert_nil(since("ALL"))
    assert_nil(since(nil))
    assert_nil(since(""))
    assert_predicate(BackfillPeriod.parse(nil), :all?)
  end

  def test_days_and_weeks
    assert_equal(Date.new(2026, 11, 3), since("30d"))
    assert_equal(Date.new(2026, 11, 5), since("4w"))
  end

  def test_calendar_months_and_years
    assert_equal(Date.new(2026, 6, 3), since("6m"))
    assert_equal(Date.new(2024, 12, 3), since("2y"))
    assert_equal(Date.new(2026, 2, 28), BackfillPeriod.parse("6m").since(Date.new(2026, 8, 31)))
    assert_equal(Date.new(2027, 2, 28), BackfillPeriod.parse("1y").since(Date.new(2028, 2, 29)))
  end

  def test_tolerates_case_and_spaces
    assert_equal(Date.new(2026, 6, 3), since(" 6M "))
    assert_equal(Date.new(2024, 12, 3), since("2 y"))
  end

  def test_rejects_invalid_values
    ["0d", "-1y", "6", "y", "6months", "1.5y", "forever", "6m2"].each do |value|
      error = assert_raises(ArgumentError, value) { BackfillPeriod.parse(value) }
      assert_includes(error.message, "e.g. 30d, 4w, 6m, 2y")
    end
  end

  def test_to_s
    assert_equal("all", BackfillPeriod.parse(nil).to_s)
    assert_equal("6m", BackfillPeriod.parse("6M").to_s)
  end
end
