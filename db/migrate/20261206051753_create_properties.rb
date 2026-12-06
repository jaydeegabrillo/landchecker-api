class CreateProperties < ActiveRecord::Migration[8.1]
  def change
    # Trigram indexes make "contains" searches (ILIKE '%richmond%') on text fast.
    enable_extension "pg_trgm"

    create_table :properties do |t|
      # The person who listed it; only they can edit or delete it. Deleting the
      # account deletes their listings.
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :title, null: false
      t.text :description
      t.decimal :price, precision: 12, scale: 2, null: false
      t.decimal :discount_price, precision: 12, scale: 2
      t.integer :rooms, null: false
      t.string :property_type, null: false
      t.string :listing_type, null: false
      t.string :status, null: false, default: "available"
      t.string :address, null: false
      t.string :suburb_or_city, null: false
      t.decimal :latitude, precision: 10, scale: 7
      t.decimal :longitude, precision: 10, scale: 7
      t.timestamps

      # The same rules as the model, so bad data cannot get in another way.
      t.check_constraint "price >= 0", name: "properties_price_not_negative"
      t.check_constraint "discount_price IS NULL OR (discount_price >= 0 AND discount_price < price)",
                         name: "properties_discount_below_price"
      t.check_constraint "rooms >= 0", name: "properties_rooms_not_negative"
      t.check_constraint "property_type IN ('house', 'apartment', 'townhouse', 'unit', 'land')",
                         name: "properties_property_type_allowed"
      t.check_constraint "listing_type IN ('sale', 'rent')", name: "properties_listing_type_allowed"
      t.check_constraint "status IN ('available', 'under_offer', 'sold', 'leased')", name: "properties_status_allowed"
      t.check_constraint "latitude IS NULL OR latitude BETWEEN -90 AND 90", name: "properties_latitude_range"
      t.check_constraint "longitude IS NULL OR longitude BETWEEN -180 AND 180", name: "properties_longitude_range"
    end

    # Searchable fields.
    # The usual search: "for sale, still available, between $X and $Y". Prices are
    # compared after any discount, so the index is on that same expression.
    add_index :properties, "listing_type, status, (COALESCE(discount_price, price))",
              name: "index_properties_on_listing_type_status_effective_price"
    add_index :properties, "(COALESCE(discount_price, price))", name: "index_properties_on_effective_price"
    add_index :properties, :property_type
    add_index :properties, :rooms
    add_index :properties, :created_at # "newest first"
    add_index :properties, %i[ latitude longitude ] # map area searches
    # Text search by suburb, address or title, including partial words.
    add_index :properties, :suburb_or_city, using: :gin, opclass: :gin_trgm_ops
    add_index :properties, :address, using: :gin, opclass: :gin_trgm_ops
    add_index :properties, :title, using: :gin, opclass: :gin_trgm_ops
  end
end
