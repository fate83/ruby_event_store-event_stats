# Demo app

A minimal Rails 8.1 app (SQLite) that uses RailsEventStore with the `ruby_event_store-event_stats` gem from the
parent folder. The RES browser, with the statistics extension, is mounted at `/res`.

```sh
cd demo
bundle install
bin/rails db:prepare
bin/rails demo:seed            # about 300,000 events over the last 14 days, then builds the rollup (~2 min)
bin/rails server               # open http://localhost:3000 (redirects to /res/event_stats)
```

## demo:seed

`demo:seed` simulates an online shop (`lib/shop_simulation.rb`) and appends the events through the RES client, so they
are stored exactly as a real app stores them. Then it runs `RubyEventStore::EventStats::Rollup#backfill`.

| Variable | Default | Meaning |
|---|---|---|
| `EVENTS` | `300000` | Approximate number of events |
| `DAYS` | `14` | Length of the simulated period, ending now |
| `SEED` | `42` | Random seed, for repeatable data |
| `RESET` | – | `RESET=1` deletes all events and stats first |

The data is shaped so that every part of the statistics page has something to show:

- daily rhythm (quiet nights, lunch and evening peaks), busier weekends, 3% growth per day
- `Loyalty::PointsEarned` starts halfway through (a feature launch)
- `Ordering::OrderConfirmationEmailSent` stops halfway, replaced by `Notifications::EmailSent` (a deprecation)
- a two-hour payment provider outage, visible as a spike of `Payments::PaymentFailed`
- `Legacy::CheckoutStarted` is stored in the first days but has no class: listed as "stored but no longer defined".
  These events live in their own `Legacy::Checkouts$…` streams, because RES can't read events without a class.
- `Payments::ChargebackReceived` is defined but never published

Event classes are in `app/events`. The browser mount is in `config/routes.rb`.
