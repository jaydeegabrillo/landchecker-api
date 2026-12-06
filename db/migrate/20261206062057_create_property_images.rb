class CreatePropertyImages < ActiveRecord::Migration[8.1]
  def change
    create_table :property_images do |t|
      # Deleting a property deletes its images.
      t.references :property, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :url, null: false
      t.string :alt_text
      t.integer :position, null: false, default: 0 # display order; 0 is the cover
      t.timestamps

      t.check_constraint "position >= 0", name: "property_images_position_not_negative"
    end

    # Loading a property's images in order, which also covers lookups by property_id.
    add_index :property_images, %i[ property_id position ]
  end
end
