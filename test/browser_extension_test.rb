# frozen_string_literal: true

require_relative "test_helper"
require "rack"
require "ruby_event_store/browser/app"
require "ruby_event_store/event_stats/browser_extension"

class BrowserExtensionTest < Minitest::Test
  include EventStatsTestHelpers

  OrderPlaced = Class.new(RubyEventStore::Event)

  def setup
    clean_tables
    @event_store = RubyEventStore::Client.new(repository: RubyEventStore::InMemoryRepository.new)
    @defined = %w[OrderPlaced OrderPaid NeverPublished]
  end

  # Rack returns bodies as binary strings; decode them so assertions on
  # non-ASCII text ("±0%", "−90%") really compare instead of never matching.
  class Utf8Client
    Response = Data.define(:status, :body)

    def initialize(app) = @mock = Rack::MockRequest.new(app)

    def get(path)
      response = @mock.get(path)
      Response.new(status: response.status, body: response.body.dup.force_encoding(Encoding::UTF_8))
    end
  end

  def web(defined: nil)
    extension = RubyEventStore::EventStats::BrowserExtension.new(defined_event_types: defined, clock: clock)
    Utf8Client.new(RubyEventStore::Browser::App.for(event_store_locator: -> { @event_store }, extensions: [extension]))
  end

  def rollup!
    RubyEventStore::EventStats::Rollup.new(clock: clock).backfill
  end

  def seed
    insert_events("OrderPlaced", Time.utc(2026, 3, 10, 10), 30)
    insert_events("OrderPlaced", Time.utc(2025, 12, 20, 10), 10)
    insert_events("OrderPaid", Time.utc(2026, 3, 11, 10), 10)
    insert_events("RemovedEvent", Time.utc(2025, 6, 1, 10), 5)
    rollup!
  end

  def test_shows_instructions_while_the_rollup_is_empty
    response = web.get("/event_stats")

    assert_equal(200, response.status)
    assert_includes(response.body, "The statistics rollup is empty")
    assert_includes(response.body, "event_stats:backfill")
  end

  def test_lists_event_types_of_the_default_period_with_share_and_change
    seed

    body = web.get("/event_stats").body

    assert_includes(body, "Event statistics")
    assert_includes(body, "Complete UTC days 2025-12-15 to 2026-03-14")
    assert_includes(body, "/event_stats/OrderPlaced")
    assert_includes(body, "/event_stats/OrderPaid")
    refute_includes(body, "/event_stats/RemovedEvent")
    assert_includes(body, "50") # all events in the last 90 days
    assert_includes(body, "80%") # OrderPlaced: 40 of 50
    assert_includes(body, "new") # nothing in the previous 90 days
    assert_includes(body, "per day")
    assert_includes(body, "<svg")
  end

  def test_period_filter
    seed

    all_time = web.get("/event_stats?period=all").body
    last_30 = web.get("/event_stats?period=30").body

    assert_includes(all_time, "/event_stats/RemovedEvent")
    assert_includes(all_time, "per month")
    refute_includes(all_time, "vs previous")
    refute_includes(last_30, "/event_stats/RemovedEvent")
    assert_includes(last_30, "vs previous 30 days")
    assert_includes(web.get("/event_stats?period=nonsense").body, %(period=90" aria-current="page"))
  end

  def test_compares_with_defined_event_types
    seed

    body = web(defined: -> { @defined }).get("/event_stats").body

    assert_includes(body, "Defined but never published (1)")
    assert_includes(body, "<li>NeverPublished</li>")
    assert_includes(body, "Stored but no longer defined (1)")
    assert_includes(body, "RemovedEvent</a>")
    assert_includes(body, "2 of 3 defined types")
  end

  def test_event_type_page_shows_monthly_history_for_long_histories
    insert_events("OrderPlaced", Time.utc(2025, 10, 20, 10), 3)
    seed

    body = web.get("/event_stats/OrderPlaced").body

    assert_includes(body, "Events per month")
    assert_includes(body, "Oct 2025")
    assert_includes(body, "Mar 2026 (partial)")
    assert_includes(body, "Jan 2026") # empty months are shown, not skipped
    assert_includes(body, "2025-10-20") # first seen
    assert_includes(body, "2026-03-10") # last seen
  end

  def test_event_type_page_shows_daily_bars_for_short_histories
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 10), 3)
    insert_events("OrderPlaced", Time.utc(2026, 3, 10, 10), 7)
    rollup!

    body = web.get("/event_stats/OrderPlaced").body

    assert_includes(body, "Events per day")
    assert_includes(body, "<td>2026-03-10</td>")
    refute_includes(body, "2026-03-14 (partial)")
    assert_includes(body, "No comparison: the rollup starts on 2026-03-01")
  end

  def test_marks_partial_months_and_does_not_compare_them
    insert_events("OrderPlaced", Time.utc(2025, 10, 20, 10), 5) # rollup starts mid October
    insert_events("OrderPlaced", Time.utc(2025, 11, 10, 10), 10)
    insert_events("OrderPlaced", Time.utc(2026, 1, 10, 10), 10)
    insert_events("OrderPlaced", Time.utc(2026, 2, 10, 10), 10)
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 10), 1) # March is still running
    rollup!

    body = web.get("/event_stats/OrderPlaced").body

    assert_includes(body, "Oct 2025 (partial)")
    assert_includes(body, "Mar 2026 (partial)")
    refute_includes(body, "Feb 2026 (partial)")
    assert_equal("–", month_change(body, "Nov 2025")) # not compared with partial Oct
    assert_equal("–", month_change(body, "Mar 2026 (partial)")) # partial, not compared with Feb
    assert_equal("±0%", month_change(body, "Feb 2026")) # both complete
    assert_includes(body, "res-stats-partial")
  end

  def test_first_month_of_a_type_introduced_mid_month_is_complete
    insert_events("OrderPlaced", Time.utc(2025, 10, 1, 10), 1)
    insert_events("OrderPaid", Time.utc(2025, 10, 20, 10), 5)
    insert_events("OrderPaid", Time.utc(2025, 11, 10, 10), 10)
    rollup!

    body = web.get("/event_stats/OrderPaid").body

    refute_includes(body, "Oct 2025 (partial)")
    assert_equal("+100%", month_change(body, "Nov 2025"))
  end

  def test_periods_never_start_before_the_rollup_and_skip_uncovered_comparisons
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 10), 4)
    rollup!

    body = web.get("/event_stats?period=30").body

    assert_includes(body, "Complete UTC days 2026-03-01 to 2026-03-14")
    assert_includes(body, "covers only 14 days and has nothing to compare with")
    assert_includes(body, "<code>bin/rails event_stats:backfill BACKFILL_PERIOD=60d</code>")
    assert_includes(web.get("/event_stats?period=365").body, "BACKFILL_PERIOD=730d")
    refute_includes(body, "vs previous")
    refute_includes(body, ">new<")
  end

  def test_compares_when_the_previous_period_is_covered
    insert_events("OrderPlaced", Time.utc(2026, 1, 1, 10), 1)
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 10), 4)
    rollup!

    body = web.get("/event_stats?period=30").body

    refute_includes(body, "covers only")
    assert_includes(body, "vs previous 30 days")
  end

  def test_marks_today_as_partial_on_daily_charts
    insert_events("OrderPlaced", Time.utc(2026, 3, 10, 10), 1)
    insert_events("OrderPlaced", NOW, 2)
    rollup!

    body = web.get("/event_stats/OrderPlaced").body

    assert_includes(body, "<td>2026-03-15 (partial)</td>")
    assert_includes(body, "res-stats-partial")
  end

  def test_event_type_page_for_unknown_type
    seed

    response = web.get("/event_stats/Nope")

    assert_equal(200, response.status)
    assert_includes(response.body, "No stored events of this type")
  end

  def test_namespaced_event_types_round_trip_through_the_url
    insert_events("Ordering::OrderPlaced", Time.utc(2026, 3, 10, 10), 2)
    rollup!

    assert_includes(web.get("/event_stats").body, "/event_stats/Ordering%3A%3AOrderPlaced")
    assert_includes(web.get("/event_stats/Ordering%3A%3AOrderPlaced").body, "Events per day")
  end

  def test_escapes_event_types_on_every_page_and_list
    malicious = "<script>alert(1)</script>"
    insert_events(malicious, Time.utc(2026, 3, 10, 10), 1)
    rollup!
    escaped = "&lt;script&gt;alert(1)&lt;/script&gt;"

    index = web(defined: -> { ["<img src=x onerror=alert(2)>"] }).get("/event_stats").body
    show = web.get("/event_stats/#{ERB::Util.url_encode(malicious)}").body

    [index, show].each do |body|
      refute_includes(body, malicious)
      assert_includes(body, escaped)
    end
    refute_includes(index, "<img src=x")
    assert_includes(index, "&lt;img src=x onerror=alert(2)&gt;") # defined but never published
  end

  def test_warns_when_the_rollup_lags_behind
    insert_events("OrderPlaced", Time.utc(2026, 3, 1, 10), 1)
    rollup!
    connection.execute("DELETE FROM event_store_event_type_daily_stats WHERE day > '2026-03-01'")

    assert_includes(web.get("/event_stats").body, "is the refresh job running?")
  end

  def test_adds_nav_link_event_link_and_stylesheet
    event = OrderPlaced.new
    @event_store.append(event)

    stream_page = web.get("/streams/all").body
    event_page = web.get("/events/#{event.event_id}").body

    assert_includes(stream_page, "Event stats")
    assert_includes(stream_page, "/extension_assets/0/ruby_event_store_event_stats.css")
    assert_equal(200, web.get("/extension_assets/0/ruby_event_store_event_stats.css").status)
    assert_includes(event_page, "Usage statistics")
    assert_includes(event_page, "/event_stats/BrowserExtensionTest%3A%3AOrderPlaced")
  end

  private

  # The "vs previous month" cell of a row in the monthly table.
  def month_change(body, month)
    body[%r{<td>#{Regexp.escape(month)}</td>\s*<td[^>]*>[^<]*</td>\s*<td[^>]*><span[^>]*>([^<]*)</span>}, 1]
  end
end
