# frozen_string_literal: true

module RubyEventStore
  module EventStats
    DEFAULT_EVENTS_TABLE = "event_store_events"
    DEFAULT_STATS_TABLE = "event_store_event_type_daily_stats"

    # Where the raw events live, where the rollup lives and which ActiveRecord
    # connection pool to use. Pass a class connected to a read replica to read
    # statistics from the replica (the Rollup must use the primary).
    class Tables
      attr_reader :connection_class, :events_table, :stats_table

      def initialize(connection_class: ::ActiveRecord::Base, events_table: DEFAULT_EVENTS_TABLE, stats_table: DEFAULT_STATS_TABLE)
        @connection_class = connection_class
        @events_table = events_table
        @stats_table = stats_table
      end

      def with_connection(&block)
        connection_class.connection_pool.with_connection(&block)
      end

      def sql(statement, *binds)
        connection_class.sanitize_sql_array([statement, *binds])
      end

      def self.to_date(value)
        case value
        when nil then nil
        when Date then value.to_date
        when String then Date.parse(value)
        else value.to_date
        end
      end
    end
  end
end
