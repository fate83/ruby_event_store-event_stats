# frozen_string_literal: true

module RubyEventStore
  module EventStats
    class Railtie < Rails::Railtie
      rake_tasks { load File.expand_path("tasks.rake", __dir__) }
    end
  end
end
