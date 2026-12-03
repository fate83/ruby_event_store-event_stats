# frozen_string_literal: true

module RubyEventStore
  module EventStats
    module Format
      module_function

      def number(value)
        value.to_i.to_s.reverse.scan(/\d{1,3}/).join(",").reverse.then { |s| value.to_i.negative? ? "-#{s}" : s }
      end

      def compact(value)
        value = value.to_f
        return number(value) if value.abs < 1_000

        units = [[1_000_000_000, "B"], [1_000_000, "M"], [1_000, "k"]]
        divisor, suffix = units.find { |limit, _| value.abs >= limit }
        "#{(value / divisor).round(1).to_s.delete_suffix('.0')}#{suffix}"
      end

      # "+12%", "-8%", "new" (nothing before), "gone" (nothing now), "±0%".
      def change(current, previous)
        return "–" if previous.nil?
        return "–" if current.zero? && previous.zero?
        return "new" if previous.zero?
        return "gone" if current.zero?

        percent = ((current - previous) * 100.0 / previous).round
        return "±0%" if percent.zero?

        percent.positive? ? "+#{percent}%" : "−#{percent.abs}%"
      end

      def change_direction(current, previous)
        return :flat if previous.nil? || current == previous

        current > previous ? :up : :down
      end

      def share(part, total)
        return "0%" if total.zero?

        percent = part * 100.0 / total
        percent < 0.1 && part.positive? ? "<0.1%" : "#{percent.round(1).to_s.delete_suffix('.0')}%"
      end

      def day(date) = date&.iso8601

      def month(date) = date.strftime("%b %Y")
    end
  end
end
