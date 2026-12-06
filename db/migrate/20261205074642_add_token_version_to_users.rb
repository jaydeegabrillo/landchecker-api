class AddTokenVersionToUsers < ActiveRecord::Migration[8.1]
  def change
    # Counts password changes. Every login token carries the number it was issued
    # under, so raising it signs the person out everywhere.
    add_column :users, :token_version, :integer, null: false, default: 0
  end
end
