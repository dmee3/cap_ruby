# frozen_string_literal: true

class SimplifyBotPoints < ActiveRecord::Migration[5.1]
  def change
    execute 'DELETE FROM bot_point_entries'
    execute 'DELETE FROM bot_points'

    drop_table :bot_point_entries

    remove_column :bot_points, :room
    add_column :bot_points, :score, :integer, default: 0
    add_column :bot_points, :reason, :string
  end
end
