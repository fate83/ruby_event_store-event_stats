# Changelog

## 0.1.0 (unreleased)

- Daily rollup of event counts per event type, filled in chunks (`Rollup#backfill`, `#refresh`, `#call`)
- Rollup migration generator, with an optional covering index on `event_store_events`
- `event_stats:backfill` and `event_stats:refresh` rake tasks
- RES browser extension: overview with period filter, trends and shares; a page per event type with monthly history;
  defined-but-never-published and stored-but-undefined event types
- Periods are clipped to the rollup's coverage; comparisons only when the previous period is covered
- Daily bars for histories up to 92 days; today and partial months drawn lighter
- `BACKFILL_PERIOD` (`all`, `30d`, `4w`, `6m`, `2y`) for `event_stats:backfill`, and `Rollup#backfill(since:)`
- Demo Rails app with a `demo:seed` task (about 300,000 simulated events over 14 days)
