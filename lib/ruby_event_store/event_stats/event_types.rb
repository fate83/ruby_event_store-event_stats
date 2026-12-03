# frozen_string_literal: true

module RubyEventStore
  module EventStats
    # Lists the event types your code defines, so the statistics page can show
    # events that are never published and stored types that no longer have a class.
    #
    # It assumes the default mapping, where event_type is the class name. If you
    # map types differently, pass your own callable to the browser extension.
    module EventTypes
      def self.from_classes(root = RubyEventStore::Event)
        descendants(root).filter_map(&:name).uniq.sort
      end

      # For Rails apps: loads all application code first, because in development
      # classes are loaded lazily and would otherwise be missing.
      def self.from_rails_app(root = RubyEventStore::Event)
        Rails.application.eager_load! unless Rails.application.config.eager_load
        from_classes(root)
      end

      def self.descendants(klass)
        klass.subclasses.flat_map { |subclass| [subclass, *descendants(subclass)] }
      end
      private_class_method :descendants
    end
  end
end
