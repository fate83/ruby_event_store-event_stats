# frozen_string_literal: true

module RubyEventStore
  module EventStats
    # Fills the daily rollup table (day, event_type, event_count) from the raw
    # events table.
    #
    # Every chunk replaces whole UTC days inside one transaction, so running it
    # again is safe and never double counts. It reads only the event_type and
    # created_at columns, never data or metadata, and never touches
    # event_store_events_in_streams.
    class Rollup
      DEFAULT_CHUNK_DAYS = 7

      # statement_timeout: milliseconds, applied per chunk on PostgreSQL only.
      def initialize(tables: Tables.new, statement_timeout: nil, clock: -> { Time.now.utc })
        @tables = tables
        @statement_timeout = statement_timeout
        @clock = clock
      end

      # Recomputes [from, to) day by day in chunks. from and to are Dates (UTC).
      # Yields (chunk_from, chunk_to) after each chunk. Returns the number of chunks.
      def call(from:, to:, chunk_days: DEFAULT_CHUNK_DAYS)
        raise ArgumentError, "chunk_days must be positive" unless chunk_days.positive?

        chunks = 0
        chunk_from = from
        while chunk_from < to
          chunk_to = [chunk_from + chunk_days, to].min
          rollup_chunk(chunk_from, chunk_to)
          chunks += 1
          yield(chunk_from, chunk_to) if block_given?
          chunk_from = chunk_to
        end
        chunks
      end

      # Recomputes the last `days` UTC days including today. Meant for a nightly
      # or hourly job; a window of 2+ days also picks up late committed events.
      def refresh(days: 2, &progress)
        raise ArgumentError, "days must be positive" unless days.positive?

        today = @clock.call.to_date
        call(from: today - (days - 1), to: today + 1, chunk_days: days, &progress)
      end

      # Recomputes everything from the first event up to today, in chunks.
      #
      # since: a Date to start at instead of the first event, to backfill only
      # recent history (see BackfillPeriod). Rollup rows before it are left
      # untouched; the statistics page starts its periods where the rollup does.
      def backfill(chunk_days: DEFAULT_CHUNK_DAYS, since: nil, &progress)
        first_day = first_event_day
        return 0 unless first_day

        today = @clock.call.to_date
        from = since ? [first_day, since].max : first_day
        return 0 if from > today

        call(from: from, to: today + 1, chunk_days: chunk_days, &progress)
      end

      def first_event_day
        @tables.with_connection do |connection|
          Tables.to_date(connection.select_value("SELECT MIN(created_at) FROM #{connection.quote_table_name(@tables.events_table)}"))
        end
      end

      private

      def rollup_chunk(from, to)
        @tables.with_connection do |connection|
          stats = connection.quote_table_name(@tables.stats_table)
          events = connection.quote_table_name(@tables.events_table)
          connection.transaction(requires_new: true) do
            apply_statement_timeout(connection)
            connection.execute(@tables.sql("DELETE FROM #{stats} WHERE day >= ? AND day < ?", from, to))
            connection.execute(@tables.sql(<<~SQL, utc_time(from), utc_time(to)))
              INSERT INTO #{stats} (day, event_type, event_count)
              SELECT DATE(created_at), event_type, COUNT(*)
              FROM #{events}
              WHERE created_at >= ? AND created_at < ?
              GROUP BY DATE(created_at), event_type
            SQL
          end
        end
      end

      def apply_statement_timeout(connection)
        return unless @statement_timeout
        return unless connection.adapter_name.match?(/postg/i)

        connection.execute("SET LOCAL statement_timeout = #{Integer(@statement_timeout)}")
      end

      def utc_time(date)
        Time.utc(date.year, date.month, date.day)
      end
    end
  end
end
