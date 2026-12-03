# frozen_string_literal: true

require "erb"

module RubyEventStore
  module EventStats
    # Single-series bar chart rendered as inline SVG on the server: no
    # JavaScript and no chart library. Hovering a bar shows a native tooltip,
    # and every chart on the page has a data table next to it.
    class BarChart
      # partial: the bucket is incomplete (e.g. the current month); drawn lighter.
      Bar = Data.define(:label, :value, :tooltip, :partial) do
        def initialize(label:, value:, tooltip:, partial: false)
          super
        end
      end

      WIDTH = 960
      HEIGHT = 260
      MARGIN_LEFT = 64
      MARGIN_RIGHT = 8
      MARGIN_TOP = 12
      MARGIN_BOTTOM = 28
      GAP = 2
      RADIUS = 4
      MAX_X_LABELS = 12

      def initialize(bars, title:)
        @bars = bars
        @title = title
      end

      def to_svg
        parts = []
        parts << %(<svg class="res-stats-chart" viewBox="0 0 #{WIDTH} #{HEIGHT}" width="100%" role="img" aria-label="#{e(@title)}">)
        parts << %(<title>#{e(@title)}</title>)
        parts.concat(grid)
        parts.concat(bars)
        parts.concat(x_labels)
        parts << %(<line class="res-stats-baseline" x1="#{MARGIN_LEFT}" x2="#{WIDTH - MARGIN_RIGHT}" y1="#{baseline}" y2="#{baseline}"/>)
        parts << "</svg>"
        parts.join
      end

      private

      def plot_width = WIDTH - MARGIN_LEFT - MARGIN_RIGHT
      def plot_height = HEIGHT - MARGIN_TOP - MARGIN_BOTTOM
      def baseline = MARGIN_TOP + plot_height
      def slot_width = @bars.empty? ? plot_width : plot_width.fdiv(@bars.size)

      def max_value
        @max_value ||= [@bars.map(&:value).max.to_i, 0].max
      end

      def tick_step
        @tick_step ||=
          begin
            raw = [max_value, 1].max.fdiv(4)
            magnitude = 10**Math.log10(raw).floor
            [1, 2, 5, 10].map { |m| m * magnitude }.find { |step| step >= raw }.then { |s| [s, 1].max }
          end
      end

      def axis_max
        [(max_value.fdiv(tick_step)).ceil, 1].max * tick_step
      end

      def y_for(value)
        baseline - (value.fdiv(axis_max) * plot_height)
      end

      def grid
        ticks = (0..(axis_max / tick_step).round).map { |i| i * tick_step }
        ticks.flat_map do |tick|
          y = r(y_for(tick))
          [
            (%(<line class="res-stats-grid" x1="#{MARGIN_LEFT}" x2="#{WIDTH - MARGIN_RIGHT}" y1="#{y}" y2="#{y}"/>) unless tick.zero?),
            %(<text class="res-stats-axis" x="#{MARGIN_LEFT - 8}" y="#{y}" dy="0.32em" text-anchor="end">#{e(Format.compact(tick))}</text>),
          ].compact
        end
      end

      def bars
        @bars.each_with_index.map do |bar, index|
          x = MARGIN_LEFT + index * slot_width
          bar_width = [slot_width - GAP, 1].max
          height = baseline - y_for(bar.value)
          mark_class = bar.partial ? "res-stats-mark res-stats-partial" : "res-stats-mark"
          mark = bar.value.positive? ? %(<path class="#{mark_class}" d="#{bar_path(x + GAP / 2.0, bar_width, height)}"/>) : ""
          <<~SVG.delete("\n")
            <g class="res-stats-bar"><title>#{e(bar.tooltip)}</title>
            <rect class="res-stats-hit" x="#{r(x)}" y="#{MARGIN_TOP}" width="#{r(slot_width)}" height="#{plot_height}"/>
            #{mark}</g>
          SVG
        end
      end

      # A bar anchored to the baseline with rounded top corners only.
      def bar_path(x, width, height)
        height = [height, 1].max
        radius = [RADIUS, width / 2.0, height].min
        top = baseline - height
        [
          "M#{r(x)},#{r(baseline)}",
          "V#{r(top + radius)}",
          "A#{r(radius)},#{r(radius)} 0 0 1 #{r(x + radius)},#{r(top)}",
          "H#{r(x + width - radius)}",
          "A#{r(radius)},#{r(radius)} 0 0 1 #{r(x + width)},#{r(top + radius)}",
          "V#{r(baseline)}",
          "Z",
        ].join
      end

      def x_labels
        every = [(@bars.size.fdiv(MAX_X_LABELS)).ceil, 1].max
        @bars.each_with_index.filter_map do |bar, index|
          next unless (index % every).zero?

          x = MARGIN_LEFT + index * slot_width + slot_width / 2
          %(<text class="res-stats-axis" x="#{r(x)}" y="#{baseline + 18}" text-anchor="middle">#{e(bar.label)}</text>)
        end
      end

      def r(number) = number.round(1)

      def e(text) = ERB::Util.html_escape(text)
    end
  end
end
