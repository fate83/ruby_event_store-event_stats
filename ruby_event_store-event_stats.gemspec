# frozen_string_literal: true

require_relative "lib/ruby_event_store/event_stats/version"

Gem::Specification.new do |spec|
  spec.name = "ruby_event_store-event_stats"
  spec.version = RubyEventStore::EventStats::VERSION
  spec.license = "MIT"
  spec.authors = ["Fabian Müller"]
  spec.summary = "Aggregated event usage statistics for RubyEventStore, shown in the RES browser"
  spec.description = <<~DESC
    Maintains a small daily rollup of event counts per event type, computed in
    chunks from the event_store_events table, and adds a statistics page to
    ruby_event_store-browser: most used events, trends over time, events that
    are defined but never published, and event types without a class.
  DESC
  spec.files = Dir["lib/**/*", "README.md", "CHANGELOG.md", "LICENSE"]
  spec.require_paths = %w[lib]
  spec.extra_rdoc_files = %w[README.md]
  spec.metadata = { "rubygems_mfa_required" => "true" }

  spec.required_ruby_version = ">= 3.2"

  spec.add_dependency "activerecord", ">= 7.0"
  spec.add_dependency "ruby_event_store", ">= 3.1", "< 4.0"
  spec.add_dependency "ruby_event_store-browser", ">= 3.1", "< 4.0"
end
