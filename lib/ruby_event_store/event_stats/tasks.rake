# frozen_string_literal: true

namespace :event_stats do
  desc "Fill the event statistics rollup from the first event until today (CHUNK_DAYS=7, STATEMENT_TIMEOUT=ms)"
  task backfill: :environment do
    rollup =
      RubyEventStore::EventStats::Rollup.new(
        statement_timeout: ENV["STATEMENT_TIMEOUT"]&.then { Integer(_1) },
      )
    chunks =
      rollup.backfill(chunk_days: Integer(ENV.fetch("CHUNK_DAYS", RubyEventStore::EventStats::Rollup::DEFAULT_CHUNK_DAYS))) do |from, to|
        puts "event_stats: rolled up #{from} ... #{to - 1}"
      end
    puts "event_stats: backfill done (#{chunks} chunks)"
  end

  desc "Recompute the last DAYS (default 2) days of the event statistics rollup"
  task refresh: :environment do
    RubyEventStore::EventStats::Rollup
      .new(statement_timeout: ENV["STATEMENT_TIMEOUT"]&.then { Integer(_1) })
      .refresh(days: Integer(ENV.fetch("DAYS", 2)))
  end
end
