# frozen_string_literal: true

require "ruby_event_store/event_stats"

module RubyEventStore
  module EventStats
    # Extension for ruby_event_store-browser (experimental extension API, RES >= 3.1).
    #
    #   RubyEventStore::Browser::App.for(
    #     event_store_locator: -> { Rails.configuration.event_store },
    #     extensions: [RubyEventStore::EventStats::BrowserExtension.new],
    #   )
    #
    # Pages read only the rollup table; nothing is counted on request.
    class BrowserExtension
      VIEWS_ROOT = File.expand_path("views", __dir__).freeze
      ASSETS_ROOT = File.expand_path("public", __dir__).freeze
      PERIODS = { "30" => 30, "90" => 90, "365" => 365, "all" => nil }.freeze
      DEFAULT_PERIOD = "90"
      DAILY_BARS_UP_TO = 92

      # query:               a Query (pass Tables with a replica connection class to read from a replica)
      # defined_event_types: optional callable returning the event type names your code defines,
      #                      e.g. -> { RubyEventStore::EventStats::EventTypes.from_rails_app }
      # clock:               callable returning the current time
      def initialize(query: Query.new, defined_event_types: nil, clock: -> { Time.now.utc })
        @query = query
        @defined_event_types = defined_event_types
        @clock = clock
      end

      def views_root = VIEWS_ROOT

      def assets_root = ASSETS_ROOT

      def nav_links(urls)
        [{ label: "Event stats", url: urls.app_url_for("event_stats") }]
      end

      def event_links(event, urls)
        [{ label: "Usage statistics", url: urls.app_url_for("event_stats", event.event_type) }]
      end

      def register_routes(router, context)
        router.add_route("GET", "/event_stats") do |params, urls|
          period = PERIODS.key?(params["period"]) ? params["period"] : DEFAULT_PERIOD
          context.render("event_stats/index", urls: urls, title: "Event statistics", **index_locals(period))
        end

        router.add_route("GET", "/event_stats/:event_type") do |params, urls|
          event_type = params.fetch("event_type")
          context.render("event_stats/show", urls: urls, title: "Statistics #{event_type}", **show_locals(event_type))
        end
      end

      private

      # The last complete UTC day: today is still in progress.
      def last_complete_day = @clock.call.to_date - 1

      def index_locals(period)
        coverage = @query.coverage
        base = { period: period, periods: PERIODS.keys, coverage: coverage, f: Format, last_day: last_complete_day }
        return base.merge(empty: true) unless coverage

        days = PERIODS.fetch(period)
        to = last_complete_day + 1
        from = days ? to - days : coverage.first
        from = [from, to - 1].min
        compare = !days.nil?
        rows = @query.counts_by_type(from: from, to: to, compare: compare)
        total = rows.sum(&:count)
        previous_total = compare ? rows.sum(&:previous_count) : nil
        totals = @query.totals_by_type

        base.merge(
          empty: false,
          from: from,
          to_inclusive: to - 1,
          compare: compare,
          rows: rows.reject { |row| row.count.zero? && row.previous_count.to_i.zero? },
          total: total,
          previous_total: previous_total,
          days_in_period: (to - from).to_i,
          last_seen: totals.to_h { |t| [t.event_type, t.last_seen] },
          lagging: coverage.last < last_complete_day,
          chart: timeline(@query.daily_counts(from: from, to: to), from, to, "All events"),
          defined: defined_types_report(totals),
        )
      end

      def show_locals(event_type)
        to = last_complete_day + 1
        total = @query.totals_by_type.find { |t| t.event_type == event_type }
        base = { event_type: event_type, total: total, f: Format, last_day: last_complete_day }
        return base unless total

        # Start at the type's first month, but not before the rollup begins:
        # a month the rollup only partly covers is marked partial.
        from = [Date.new(total.first_seen.year, total.first_seen.month, 1), @query.coverage.first].max
        to = [to, total.last_seen + 1].max
        daily = @query.daily_counts(from: from, to: to, event_type: event_type)
        recent = @query.counts_by_type(from: last_complete_day - 29, to: last_complete_day + 1).find { |r| r.event_type == event_type }
        months = monthly(daily, from, to)

        base.merge(
          recent_count: recent ? recent.count : 0,
          recent_previous_count: recent ? recent.previous_count : 0,
          months: months,
          chart: BarChart.new(
            months.map { |month| month_bar(month) },
            title: "#{event_type} per month",
          ).to_svg,
        )
      end

      def timeline(daily, from, to, title)
        if (to - from) <= DAILY_BARS_UP_TO
          bars =
            (from...to).map do |day|
              count = daily.fetch(day, 0)
              BarChart::Bar.new(label: day.strftime("%b %-d"), value: count, tooltip: "#{Format.day(day)}: #{Format.number(count)} events")
            end
          { granularity: "day", svg: BarChart.new(bars, title: "#{title} per day").to_svg, table: (from...to).map { |day| [Format.day(day), daily.fetch(day, 0)] } }
        else
          months = monthly(daily, from, to)
          svg = BarChart.new(months.map { |month| month_bar(month) }, title: "#{title} per month").to_svg
          { granularity: "month", svg: svg, table: months.map { |month| [month.name, month.count] } }
        end
      end

      Month = Data.define(:month, :count, :partial) do
        def name = partial ? "#{Format.month(month)} (partial)" : Format.month(month)
      end

      # One Month per calendar month touching [from, to). A month is partial
      # when the range does not cover all of it.
      def monthly(daily, from, to)
        counts = Hash.new(0)
        daily.each { |day, count| counts[Date.new(day.year, day.month, 1)] += count }
        month = Date.new(from.year, from.month, 1)
        result = []
        while month < to
          result << Month.new(month: month, count: counts[month], partial: from > month || to < month.next_month)
          month = month.next_month
        end
        result
      end

      def month_bar(month)
        BarChart::Bar.new(
          label: month.month.strftime("%b %y"),
          value: month.count,
          tooltip: "#{month.name}: #{Format.number(month.count)} events",
          partial: month.partial,
        )
      end

      def defined_types_report(totals)
        return unless @defined_event_types

        defined = @defined_event_types.call.map(&:to_s).uniq.sort
        seen = totals.map(&:event_type)
        {
          list: defined,
          count: defined.size,
          never_published: defined - seen,
          without_class: totals.reject { |t| defined.include?(t.event_type) },
        }
      end
    end
  end
end
