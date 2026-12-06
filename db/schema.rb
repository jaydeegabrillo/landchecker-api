# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_07_090000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"

  create_table "properties", force: :cascade do |t|
    t.bigint "seller_id"
    t.string "title", null: false
    t.text "description"
    t.decimal "price", precision: 12, scale: 2, null: false
    t.decimal "discount_price", precision: 12, scale: 2
    t.integer "rooms", null: false
    t.string "property_type", null: false
    t.string "listing_type", null: false
    t.string "status", default: "available", null: false
    t.string "address", null: false
    t.string "suburb_or_city", null: false
    t.decimal "latitude", precision: 10, scale: 7
    t.decimal "longitude", precision: 10, scale: 7
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "contact_name", null: false
    t.string "contact_email"
    t.string "contact_phone"
    t.index "COALESCE(discount_price, price)", name: "index_properties_on_effective_price"
    t.index "listing_type, status, COALESCE(discount_price, price)", name: "index_properties_on_listing_type_status_effective_price"
    t.index ["address"], name: "index_properties_on_address", opclass: :gin_trgm_ops, using: :gin
    t.index ["created_at"], name: "index_properties_on_created_at"
    t.index ["latitude", "longitude"], name: "index_properties_on_latitude_and_longitude"
    t.index ["property_type"], name: "index_properties_on_property_type"
    t.index ["rooms"], name: "index_properties_on_rooms"
    t.index ["seller_id", "created_at"], name: "index_properties_on_seller_id_and_created_at"
    t.index ["suburb_or_city"], name: "index_properties_on_suburb_or_city", opclass: :gin_trgm_ops, using: :gin
    t.index ["title"], name: "index_properties_on_title", opclass: :gin_trgm_ops, using: :gin
    t.check_constraint "contact_email IS NOT NULL OR contact_phone IS NOT NULL", name: "properties_contact_email_or_phone"
    t.check_constraint "discount_price IS NULL OR discount_price >= 0::numeric AND discount_price < price", name: "properties_discount_below_price"
    t.check_constraint "latitude IS NULL OR latitude >= '-90'::integer::numeric AND latitude <= 90::numeric", name: "properties_latitude_range"
    t.check_constraint "listing_type::text = ANY (ARRAY['sale'::character varying, 'rent'::character varying]::text[])", name: "properties_listing_type_allowed"
    t.check_constraint "longitude IS NULL OR longitude >= '-180'::integer::numeric AND longitude <= 180::numeric", name: "properties_longitude_range"
    t.check_constraint "price >= 0::numeric", name: "properties_price_not_negative"
    t.check_constraint "property_type::text = ANY (ARRAY['house'::character varying, 'apartment'::character varying, 'townhouse'::character varying, 'unit'::character varying, 'land'::character varying]::text[])", name: "properties_property_type_allowed"
    t.check_constraint "rooms >= 0", name: "properties_rooms_not_negative"
    t.check_constraint "status::text = ANY (ARRAY['available'::character varying, 'under_offer'::character varying, 'sold'::character varying, 'leased'::character varying]::text[])", name: "properties_status_allowed"
  end

  create_table "property_images", force: :cascade do |t|
    t.bigint "property_id", null: false
    t.string "url", null: false
    t.string "alt_text"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["property_id", "position"], name: "index_property_images_on_property_id_and_position"
    t.check_constraint "\"position\" >= 0", name: "property_images_position_not_negative"
  end

  create_table "revoked_tokens", force: :cascade do |t|
    t.string "jti", null: false
    t.datetime "expires_at", null: false
    t.index ["expires_at"], name: "index_revoked_tokens_on_expires_at"
    t.index ["jti"], name: "index_revoked_tokens_on_jti", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.string "email", null: false
    t.string "name", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "token_version", default: 0, null: false
    t.index ["email"], name: "index_users_on_email", unique: true
  end

  create_table "watchlist_items", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "property_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["property_id"], name: "index_watchlist_items_on_property_id"
    t.index ["user_id", "property_id"], name: "index_watchlist_items_on_user_id_and_property_id", unique: true
  end

  add_foreign_key "properties", "users", column: "seller_id", on_delete: :cascade
  add_foreign_key "property_images", "properties", on_delete: :cascade
  add_foreign_key "watchlist_items", "properties", on_delete: :cascade
  add_foreign_key "watchlist_items", "users", on_delete: :cascade
end
