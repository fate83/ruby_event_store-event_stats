# frozen_string_literal: true

require_relative "test_helper"

class FormatAndChartTest < Minitest::Test
  Format = RubyEventStore::EventStats::Format
  BarChart = RubyEventStore::EventStats::BarChart

  def test_number
    assert_equal("0", Format.number(0))
    assert_equal("999", Format.number(999))
    assert_equal("1,000", Format.number(1000))
    assert_equal("4,123,456", Format.number(4_123_456))
  end

  def test_compact
    assert_equal("500", Format.compact(500))
    assert_equal("1.5k", Format.compact(1500))
    assert_equal("4M", Format.compact(4_000_000))
  end

  def test_change
    assert_equal("+50%", Format.change(150, 100))
    assert_equal("−25%", Format.change(75, 100))
    assert_equal("±0%", Format.change(100, 100))
    assert_equal("new", Format.change(5, 0))
    assert_equal("gone", Format.change(0, 5))
    assert_equal("–", Format.change(0, 0))
    assert_equal("–", Format.change(5, nil))
  end

  def test_share
    assert_equal("25%", Format.share(1, 4))
    assert_equal("33.3%", Format.share(1, 3))
    assert_equal("<0.1%", Format.share(1, 10_000))
    assert_equal("0%", Format.share(0, 0))
  end

  def test_chart_draws_one_bar_group_per_value_with_tooltips
    bars = [3, 0, 7].each_with_index.map { |v, i| BarChart::Bar.new(label: "d#{i}", value: v, tooltip: "day #{i}: #{v}") }

    svg = BarChart.new(bars, title: "Events").to_svg

    assert_equal(3, svg.scan('class="res-stats-bar"').size)
    assert_equal(2, svg.scan('class="res-stats-mark"').size)
    assert_includes(svg, "<title>day 1: 0</title>")
  end

  def test_chart_escapes_labels_and_tooltips
    bars = [BarChart::Bar.new(label: "<b>", value: 1, tooltip: "<script>x</script>")]

    svg = BarChart.new(bars, title: "<i>").to_svg

    refute_includes(svg, "<script>")
    refute_includes(svg, "<b>")
    assert_includes(svg, "&lt;script&gt;")
  end

  def test_chart_with_only_zeros_or_no_bars
    assert_includes(BarChart.new([BarChart::Bar.new(label: "a", value: 0, tooltip: "a")], title: "t").to_svg, "<svg")
    assert_includes(BarChart.new([], title: "t").to_svg, "</svg>")
  end
end
