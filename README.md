# ruby_event_store-event_stats

Event usage statistics for [RailsEventStore](https://railseventstore.org), shown as a page in the RES browser:

- which event types are used, how often and with what share
- how usage changes over time (per day or month, compared with the previous period)
- event classes that are **defined but never published**
- stored event types that **no longer have a class** (they break reads and replays)

It is built to be safe on large event stores (millions of events). Nothing is counted when a page loads. A job
condenses `event_store_events` into a small daily rollup table, `(day, event_type, event_count)`, in chunks, and
every page reads only that table. The job reads just `event_type` and `created_at`, never `data` or `metadata`,
and never touches `event_store_events_in_streams`.

## Requirements

- Ruby >= 3.3, ActiveRecord 7.2 to 8.x
- `ruby_event_store` and `ruby_event_store-browser` >= 3.1 (the browser extension API is marked experimental
  upstream, so pin your RES version and check this gem after RES upgrades)
- The ActiveRecord event repository (PostgreSQL, MySQL or SQLite)

## Installation

```ruby
# Gemfile
gem "ruby_event_store-event_stats"
```

```sh
bin/rails generate ruby_event_store:event_stats   # creates the rollup table migration
bin/rails db:migrate
bin/rails event_stats:backfill                    # once: rolls up all history in chunks of 7 days
```

On a large store you may only need recent history. `BACKFILL_PERIOD` limits how far back the backfill goes:

```sh
bin/rails event_stats:backfill BACKFILL_PERIOD=6m   # also 30d, 4w, 2y; default: all
```

Months and years are calendar months and years, counted back from today (UTC). Rollup rows before that date are
left as they are, and the statistics page starts its periods where the rollup starts. You can run a longer backfill
later.

Optional: `--covering-index` also adds an index on `event_store_events (created_at, event_type)`. It lets
PostgreSQL count from the index alone (an index-only scan) instead of reading table rows. The migration
creates it `CONCURRENTLY` on PostgreSQL. On a large table, still run it at a quiet time.

### Keep the rollup current

Recompute the last 2 days on a schedule. Each run replaces whole days, so it never double counts, and the
2-day window also picks up events whose transactions committed late.

```ruby
class RefreshEventStatsJob < ApplicationJob
  def perform
    RubyEventStore::EventStats::Rollup.new(statement_timeout: 60_000).refresh(days: 2)
  end
end
```

Run it nightly or hourly (solid_queue recurring tasks, sidekiq-cron, cron with `bin/rails event_stats:refresh`).

### Mount the browser with the extension

The `RailsEventStore::Browser` engine does not accept extensions, so mount the Rack app yourself:

```ruby
# config/routes.rb
require "ruby_event_store/event_stats/browser_extension"

Rails.application.routes.draw do
  authenticate :user, ->(user) { user.admin? } do
    mount RubyEventStore::Browser::App.for(
      event_store_locator: -> { Rails.configuration.event_store },
      views_root: Rails.root.join("app/views/ruby_event_store_browser"),
      extensions: [
        RubyEventStore::EventStats::BrowserExtension.new(
          defined_event_types: -> { RubyEventStore::EventStats::EventTypes.from_rails_app },
        ),
      ],
    ) => "/res"
  end
end
```

This adds:

- **Event stats** in the browser's top navigation: `/res/event_stats?period=30|90|365|all`
- a page per event type, `/res/event_stats/:event_type`, with monthly history, first and last seen
- a **Usage statistics** button on every event page

`defined_event_types` is optional. Without it, the "defined but never published" and "no longer defined"
sections are hidden. `EventTypes.from_rails_app` eager-loads your app (in development) and lists every named
subclass of `RubyEventStore::Event`. If you map event types differently from class names, pass your own
callable that returns the type strings.

## What the numbers mean

- Days are **UTC** calendar days.
- Periods end at the **last complete day** (yesterday, UTC). Today is still in progress, so it isn't counted.
- "vs previous N days" compares with the N days right before the period. *new* means nothing in the previous
  period; *gone* means nothing in this one.
- A period never starts before the rollup does: days without data are unknown, not zero. If the previous period
  isn't fully covered by the rollup, the page shows no comparison rather than calling everything *new*.
- Histories up to 92 days are shown per day, longer ones per month.
- Lighter bars are **partial**: today, the current month, or a month the rollup only partly covers. Partial months are
  never used for month-over-month changes.
- If the rollup ends before yesterday, the page warns that the refresh job may not be running.

## Configuration

```ruby
tables = RubyEventStore::EventStats::Tables.new(
  connection_class: ActiveRecord::Base,                   # whose connection pool to use
  events_table: "event_store_events",
  stats_table: "event_store_event_type_daily_stats",
)

RubyEventStore::EventStats::Rollup.new(tables: tables, statement_timeout: 60_000) # ms, PostgreSQL only
RubyEventStore::EventStats::BrowserExtension.new(query: RubyEventStore::EventStats::Query.new(tables: tables))
```

**Read replica:** give `Query` a `Tables` whose `connection_class` is an abstract model connected to the replica
(`connects_to database: { reading: :replica }`). The `Rollup` writes, so it must use the primary.

### Rake tasks

| Task | Environment |
|---|---|
| `event_stats:backfill` | `BACKFILL_PERIOD` (`all` (default), `30d`, `4w`, `6m`, `2y`), `CHUNK_DAYS` (default 7), `STATEMENT_TIMEOUT` (ms) |
| `event_stats:refresh` | `DAYS` (default 2), `STATEMENT_TIMEOUT` (ms) |

### Ruby API

```ruby
rollup = RubyEventStore::EventStats::Rollup.new
rollup.backfill(chunk_days: 7) { |from, to| puts "#{from}...#{to}" }
rollup.backfill(since: RubyEventStore::EventStats::BackfillPeriod.parse("6m").since(Date.today)) # or any Date
rollup.refresh(days: 2)
rollup.call(from: Date.new(2026, 1, 1), to: Date.new(2026, 2, 1)) # recompute any range [from, to)

query = RubyEventStore::EventStats::Query.new
query.coverage                                                      # => [first_day, last_day]
query.counts_by_type(from: Date.today - 30, to: Date.today)        # current vs previous period per type
query.totals_by_type                                                # all-time count, first and last seen
query.daily_counts(from: Date.today - 30, to: Date.today, event_type: "Ordering::OrderPlaced")
```

## Demo app

`demo/` contains a small Rails app with a task that generates about 300,000 realistic events over two weeks. See
[demo/README.md](demo/README.md).

## Development

```sh
bundle install
bundle exec rake test                          # in-memory SQLite
gem build ruby_event_store-event_stats.gemspec
```

To run the tests against PostgreSQL or MySQL, install the optional driver group and set `DATABASE_URL`:

```sh
BUNDLE_WITH=postgres bundle install
DATABASE_URL=postgres://postgres:postgres@localhost/event_stats_test bundle exec rake test

BUNDLE_WITH=mysql bundle install
DATABASE_URL=mysql2://root:root@127.0.0.1/event_stats_test bundle exec rake test
```

`RAILS_VERSION` and `RES_VERSION` pin the ActiveRecord and RES versions, e.g. `RAILS_VERSION="~> 7.2.0"
RES_VERSION="~> 3.1.0"` for the lowest supported versions.

CI (`.github/workflows/test.yml`) runs the tests on Ruby 3.3 to 4.0 with SQLite, PostgreSQL 17 and MySQL 8.4,
on the latest versions and on the lowest supported ones (Rails 7.2, RES 3.1). It also checks that the gem builds
without warnings.
