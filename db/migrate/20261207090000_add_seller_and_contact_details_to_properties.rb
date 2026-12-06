# The listing's owner becomes an optional "seller" (a person with an account),
# and every listing carries its own contact details, so listings without a
# seller account (an agency, an import) can still be enquired about.
class AddSellerAndContactDetailsToProperties < ActiveRecord::Migration[8.1]
  def up
    rename_column :properties, :user_id, :seller_id
    change_column_null :properties, :seller_id, true
    # "My listings" reads one seller's listings newest first.
    remove_index :properties, :seller_id
    add_index :properties, %i[ seller_id created_at ]

    add_column :properties, :contact_name, :string
    add_column :properties, :contact_email, :string
    add_column :properties, :contact_phone, :string

    # Existing listings are contacted through their seller's account details.
    execute <<~SQL.squish
      UPDATE properties
      SET contact_name = users.name, contact_email = users.email
      FROM users
      WHERE users.id = properties.seller_id
    SQL

    change_column_null :properties, :contact_name, false
    add_check_constraint :properties, "contact_email IS NOT NULL OR contact_phone IS NOT NULL",
                         name: "properties_contact_email_or_phone"
  end

  def down
    remove_check_constraint :properties, name: "properties_contact_email_or_phone"
    remove_column :properties, :contact_phone
    remove_column :properties, :contact_email
    remove_column :properties, :contact_name

    # Listings without a seller cannot go back to a required owner.
    execute "DELETE FROM properties WHERE seller_id IS NULL"
    remove_index :properties, %i[ seller_id created_at ]
    add_index :properties, :seller_id
    change_column_null :properties, :seller_id, false
    rename_column :properties, :seller_id, :user_id
  end
end
