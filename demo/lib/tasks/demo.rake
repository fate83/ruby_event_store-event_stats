# frozen_string_literal: true

namespace :demo do
  desc "Simulate shop traffic: EVENTS (default 300000) over DAYS (default 14), then build the stats rollup. RESET=1 clears existing events first."
  task seed: :environment do
    total = Integer(ENV.fetch("EVENTS", 300_000))
    days = Integer(ENV.fetch("DAYS", 14))
    seed = Integer(ENV.fetch("SEED", 42))

    if ENV["RESET"] == "1"
      %w[event_store_events_in_streams event_store_events event_store_event_type_daily_stats].each do |table|
        ActiveRecord::Base.connection.execute("DELETE FROM #{table}")
      end
      puts "demo: cleared existing events"
    end

    puts "demo: simulating about #{total} events over #{days} days"
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    written =
      ShopSimulation.new(
        event_store: Rails.configuration.event_store,
        total: total,
        days: days,
        seed: seed,
        progress: ->(hour, count) { puts "demo: #{hour.to_date} done, #{count} events so far" },
      ).call
    seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    puts "demo: appended #{written} events in #{seconds.round(1)}s"

    RubyEventStore::EventStats::Rollup.new.backfill { |from, to| puts "demo: rolled up #{from} ... #{to - 1}" }
    puts "demo: done. Start the server with bin/rails server and open http://localhost:3000/res/event_stats"
  end
end
