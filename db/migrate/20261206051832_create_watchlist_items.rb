class CreateWatchlistItems < ActiveRecord::Migration[8.1]
  def change
    create_table :watchlist_items do |t|
      # Deleting a person or a property removes the matching watchlist rows.
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :property, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end

    # A person saves a property once. This index also serves "my watchlist"
    # lookups by user_id, so user_id needs no index of its own.
    add_index :watchlist_items, %i[ user_id property_id ], unique: true
  end
end
