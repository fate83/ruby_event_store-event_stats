# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module RubyEventStore
  # bin/rails generate ruby_event_store:event_stats [--covering-index]
  class EventStatsGenerator < Rails::Generators::Base
    include ::ActiveRecord::Generators::Migration

    source_root File.expand_path("templates", __dir__)

    class_option :covering_index,
                 type: :boolean,
                 default: false,
                 desc: "Also add an index on event_store_events (created_at, event_type), so the rollup never reads table rows"

    def create_rollup_table_migration
      migration_template "create_event_type_daily_stats.rb.erb", "db/migrate/create_event_store_event_type_daily_stats.rb"
    end

    def create_covering_index_migration
      return unless options[:covering_index]

      migration_template "add_event_stats_covering_index.rb.erb", "db/migrate/add_event_stats_covering_index_to_event_store_events.rb"
    end

    private

    def migration_version
      "[#{::ActiveRecord::Migration.current_version}]"
    end
  end
end
