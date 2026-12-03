# frozen_string_literal: true

class CreateEventStoreEventTypeDailyStats < ActiveRecord::Migration[8.1]
  def change
    create_table :event_store_event_type_daily_stats do |t|
      t.date    :day,         null: false
      t.string  :event_type,  null: false
      t.bigint  :event_count, null: false

      t.index [:day, :event_type], unique: true, name: "index_event_type_daily_stats_on_day_and_type"
      t.index [:event_type, :day], name: "index_event_type_daily_stats_on_type_and_day"
    end
  end
end
