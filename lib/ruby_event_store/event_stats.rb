# frozen_string_literal: true

require "date"
require "active_record"
require "ruby_event_store"

require_relative "event_stats/version"
require_relative "event_stats/tables"
require_relative "event_stats/rollup"
require_relative "event_stats/backfill_period"
require_relative "event_stats/query"
require_relative "event_stats/event_types"
require_relative "event_stats/format"
require_relative "event_stats/bar_chart"

module RubyEventStore
  module EventStats
    autoload :BrowserExtension, "ruby_event_store/event_stats/browser_extension"
  end
end

require_relative "event_stats/railtie" if defined?(Rails::Railtie)
