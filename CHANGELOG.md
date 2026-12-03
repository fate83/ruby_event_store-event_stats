# Changelog

## 0.1.0 (unreleased)

- Daily rollup of event counts per event type, filled in chunks (`Rollup#backfill`, `#refresh`, `#call`)
- Rollup migration generator, with an optional covering index on `event_store_events`
- `event_stats:backfill` and `event_stats:refresh` rake tasks
- RES browser extension: overview with period filter, trends and shares; a page per event type with monthly history;
  defined-but-never-published and stored-but-undefined event types
