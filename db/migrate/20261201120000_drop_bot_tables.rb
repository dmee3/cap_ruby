# frozen_string_literal: true

class DropBotTables < ActiveRecord::Migration[7.2]
  def change
    drop_table :bot_points do |t|
      t.string :name
      t.timestamps precision: nil
      t.integer :score, default: 0
      t.string :reason
    end

    drop_table :bot_sayings do |t|
      t.string :saying
      t.timestamps precision: nil
    end
  end
end
