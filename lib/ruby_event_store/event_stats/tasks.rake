# frozen_string_literal: true

namespace :event_stats do
  desc "Fill the event statistics rollup up to today (BACKFILL_PERIOD=all|30d|4w|6m|2y, CHUNK_DAYS=7, STATEMENT_TIMEOUT=ms)"
  task backfill: :environment do
    # Validate input before touching the database.
    period = RubyEventStore::EventStats::BackfillPeriod.parse(ENV["BACKFILL_PERIOD"])
    chunk_days = Integer(ENV.fetch("CHUNK_DAYS", RubyEventStore::EventStats::Rollup::DEFAULT_CHUNK_DAYS))
    statement_timeout = ENV["STATEMENT_TIMEOUT"]&.then { Integer(_1) }
    since = period.since(Time.now.utc.to_date)

    puts(since ? "event_stats: backfilling #{period} back, from #{since}" : "event_stats: backfilling all history")
    chunks =
      RubyEventStore::EventStats::Rollup
        .new(statement_timeout: statement_timeout)
        .backfill(chunk_days: chunk_days, since: since) { |from, to| puts "event_stats: rolled up #{from} ... #{to - 1}" }
    puts "event_stats: backfill done (#{chunks} chunks)"
  end

  desc "Recompute the last DAYS (default 2) days of the event statistics rollup"
  task refresh: :environment do
    RubyEventStore::EventStats::Rollup
      .new(statement_timeout: ENV["STATEMENT_TIMEOUT"]&.then { Integer(_1) })
      .refresh(days: Integer(ENV.fetch("DAYS", 2)))
  end
end
