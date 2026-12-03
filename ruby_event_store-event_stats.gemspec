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
  spec.homepage = "https://github.com/fate83/ruby_event_store-event_stats"
  spec.files = Dir["lib/**/*", "README.md", "CHANGELOG.md", "LICENSE"]
  spec.require_paths = %w[lib]
  spec.extra_rdoc_files = %w[README.md]
  spec.metadata = {
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/main/CHANGELOG.md",
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "rubygems_mfa_required" => "true",
  }

  # RES 3.1+ itself requires Ruby 3.3.
  spec.required_ruby_version = ">= 3.3"

  # Rails 7.2 is the oldest Rails version still maintained. CI tests the
  # lowest and highest supported versions.
  spec.add_dependency "activerecord", ">= 7.2", "< 9"
  # 3.1 introduced the browser extension API this gem plugs into.
  spec.add_dependency "ruby_event_store", ">= 3.1", "< 4.0"
  spec.add_dependency "ruby_event_store-browser", ">= 3.1", "< 4.0"
end
