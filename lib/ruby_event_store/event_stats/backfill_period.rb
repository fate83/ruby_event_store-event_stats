# frozen_string_literal: true

module RubyEventStore
  module EventStats
    # Parses how far back to backfill: "all", or a number followed by a unit,
    # d (days), w (weeks), m (months) or y (years): "30d", "4w", "6m", "2y".
    #
    #   BackfillPeriod.parse("6m").since(Date.new(2026, 12, 3)) # => 2026-06-03
    #   BackfillPeriod.parse("all").since(today)                # => nil, no limit
    class BackfillPeriod
      FORMAT = /\A\s*(?:(?<all>all)|(?<amount>\d+)\s*(?<unit>[dwmy]))\s*\z/i
      private_constant :FORMAT

      ALL = "all"

      def self.parse(value)
        value = ALL if value.nil? || value.to_s.strip.empty?
        match = FORMAT.match(value.to_s)
        unless match && (match[:all] || Integer(match[:amount]).positive?)
          raise ArgumentError,
                "Invalid backfill period #{value.inspect}: use all, or a positive number with d, w, m or y (e.g. 30d, 4w, 6m, 2y)"
        end

        match[:all] ? new(nil, nil) : new(Integer(match[:amount]), match[:unit].downcase)
      end

      attr_reader :amount, :unit

      def initialize(amount, unit)
        @amount = amount
        @unit = unit
      end

      def all? = amount.nil?

      # The first day to roll up, or nil for no limit. Months and years are
      # calendar months and years: 6m from 2026-08-31 is 2026-02-28.
      def since(today)
        case unit
        when nil then nil
        when "d" then today - amount
        when "w" then today - amount * 7
        when "m" then today << amount
        when "y" then today << (amount * 12)
        end
      end

      def to_s = all? ? ALL : "#{amount}#{unit}"
    end
  end
end
