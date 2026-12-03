# frozen_string_literal: true

require "erb"
require "securerandom"
require "minitest/autorun"
# Loaded on purpose: it defines RubyEventStore::ActiveRecord, which shadows
# ::ActiveRecord inside the RubyEventStore namespace, as in every RES app.
require "ruby_event_store/active_record"
require "ruby_event_store/event_stats"

# In-memory SQLite by default. Set DATABASE_URL to run against PostgreSQL or
# MySQL, e.g. postgres://postgres:postgres@localhost/event_stats_test or
# mysql2://root:root@127.0.0.1/event_stats_test
# Leave it unset for SQLite: ActiveRecord rejects an empty DATABASE_URL.
ActiveRecord::Base.establish_connection(ENV.fetch("DATABASE_URL", "sqlite3::memory:"))
ActiveRecord::Migration.verbose = false

ActiveRecord::Schema.define do
  # Same columns as the RES event_store_events table.
  create_table :event_store_events, force: true do |t|
    t.string :event_id, null: false, index: { unique: true }
    t.string :event_type, null: false, index: true
    t.text :metadata
    t.text :data, null: false
    t.datetime :created_at, null: false, precision: 6, index: true
    t.datetime :valid_at, null: true, precision: 6
  end
end

# Create the rollup table from the generator's own migration template.
template = File.expand_path("../lib/generators/ruby_event_store/templates/create_event_type_daily_stats.rb.erb", __dir__)
eval(ERB.new(File.read(template)).result_with_hash(migration_version: "[#{ActiveRecord::Migration.current_version}]")) # rubocop:disable Security/Eval
ActiveRecord::Base.connection.drop_table(:event_store_event_type_daily_stats, if_exists: true)
CreateEventStoreEventTypeDailyStats.new.migrate(:up)

module EventStatsTestHelpers
  NOW = Time.utc(2026, 3, 15, 12, 0, 0)

  def clock = -> { NOW }

  def connection = ActiveRecord::Base.connection

  def clean_tables
    connection.execute("DELETE FROM event_store_events")
    connection.execute("DELETE FROM event_store_event_type_daily_stats")
  end

  def insert_events(event_type, at, count = 1)
    rows =
      Array.new(count) do
        { event_id: SecureRandom.uuid, event_type: event_type, data: "{}", metadata: "{}", created_at: at }
      end
    rows.each do |row|
      connection.execute(
        ActiveRecord::Base.sanitize_sql_array(
          ["INSERT INTO event_store_events (event_id, event_type, data, metadata, created_at) VALUES (?, ?, ?, ?, ?)",
           row[:event_id], row[:event_type], row[:data], row[:metadata], row[:created_at]],
        ),
      )
    end
  end

  def stats_rows
    connection
      .select_rows("SELECT day, event_type, event_count FROM event_store_event_type_daily_stats ORDER BY day, event_type")
      .map { |day, type, count| [RubyEventStore::EventStats::Tables.to_date(day), type, count.to_i] }
  end
end
