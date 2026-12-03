# frozen_string_literal: true

require "ruby_event_store/event_stats/browser_extension"

Rails.application.routes.draw do
  # No authentication: this is a local demo. Protect the mount in a real app.
  mount RubyEventStore::Browser::App.for(
          event_store_locator: -> { Rails.configuration.event_store },
          extensions: [
            RubyEventStore::EventStats::BrowserExtension.new(
              defined_event_types: -> { RubyEventStore::EventStats::EventTypes.from_rails_app },
            ),
          ],
        ) => "/res"

  root to: redirect("/res/event_stats")
end
