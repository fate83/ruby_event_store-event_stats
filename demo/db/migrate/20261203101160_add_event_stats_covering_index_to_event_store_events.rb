# frozen_string_literal: true

# Lets the statistics rollup count events from the index alone (an index-only
# scan on PostgreSQL), without reading data or metadata from the table.
class AddEventStatsCoveringIndexToEventStoreEvents < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :event_store_events, [:created_at, :event_type],
              name: "index_event_store_events_on_created_at_and_event_type",
              **(connection.adapter_name.match?(/postg/i) ? { algorithm: :concurrently } : {})
  end
end
