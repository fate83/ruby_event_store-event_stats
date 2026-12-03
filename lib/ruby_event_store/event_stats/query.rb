# frozen_string_literal: true

module RubyEventStore
  module EventStats
    # Read side: every method reads only the small rollup table.
    class Query
      TypeCount = Data.define(:event_type, :count, :previous_count)
      TypeTotal = Data.define(:event_type, :count, :first_seen, :last_seen)

      def initialize(tables: Tables.new)
        @tables = tables
      end

      # [first_day, last_day] covered by the rollup, or nil when it is empty.
      def coverage
        row = select_rows("SELECT MIN(day), MAX(day) FROM #{stats}").first
        return if row.nil? || row[0].nil?

        [Tables.to_date(row[0]), Tables.to_date(row[1])]
      end

      # Counts per event type for days in [from, to). With compare: true it
      # also counts the period of the same length right before `from`, so types
      # that dropped to zero show up too. Sorted by count, largest first.
      def counts_by_type(from:, to:, compare: true)
        previous_from = from - (to - from)
        rows =
          if compare
            select_rows(<<~SQL, from, from, previous_from, to)
              SELECT event_type,
                     SUM(CASE WHEN day >= ? THEN event_count ELSE 0 END),
                     SUM(CASE WHEN day < ? THEN event_count ELSE 0 END)
              FROM #{stats}
              WHERE day >= ? AND day < ?
              GROUP BY event_type
            SQL
          else
            select_rows("SELECT event_type, SUM(event_count), 0 FROM #{stats} WHERE day >= ? AND day < ? GROUP BY event_type", from, to)
          end
        rows
          .map { |type, count, previous| TypeCount.new(event_type: type, count: count.to_i, previous_count: compare ? previous.to_i : nil) }
          .sort_by { |row| [-row.count, -row.previous_count.to_i, row.event_type] }
      end

      # All-time totals, first and last day seen, for every event type in the rollup.
      def totals_by_type
        select_rows("SELECT event_type, SUM(event_count), MIN(day), MAX(day) FROM #{stats} GROUP BY event_type")
          .map do |type, count, first_seen, last_seen|
            TypeTotal.new(event_type: type, count: count.to_i, first_seen: Tables.to_date(first_seen), last_seen: Tables.to_date(last_seen))
          end
          .sort_by { |row| [-row.count, row.event_type] }
      end

      # { Date => count } for days in [from, to) that have events, optionally
      # for a single event type.
      def daily_counts(from:, to:, event_type: nil)
        type_filter = event_type ? " AND event_type = ?" : ""
        binds = [from, to, *([event_type] if event_type)]
        select_rows("SELECT day, SUM(event_count) FROM #{stats} WHERE day >= ? AND day < ?#{type_filter} GROUP BY day", *binds)
          .to_h { |day, count| [Tables.to_date(day), count.to_i] }
      end

      private

      def stats
        @tables.with_connection { |connection| connection.quote_table_name(@tables.stats_table) }
      end

      def select_rows(statement, *binds)
        @tables.with_connection { |connection| connection.select_rows(@tables.sql(statement, *binds)) }
      end
    end
  end
end
