# frozen_string_literal: true

class CreateNaughtyWordsLists < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    # MySQL does not allow a default on JSON columns.
    metadata_options = connection.adapter_name.match?(/mysql|trilogy/i) ? {} : { default: {} }

    create_table :naughty_words_lists do |t|
      t.string :word, null: false
      t.string :list_type, null: false # 'deny' or 'allow'
      t.string :category
      t.string :severity               # "high" | "medium" | "low"
      t.text   :context
      t.string :added_by
      t.json   :metadata, **metadata_options
      t.timestamps

      t.index [:word, :list_type], unique: true
      t.index :category
      t.index :severity
    end
  end
end 
