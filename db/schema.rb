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

ActiveRecord::Schema[8.1].define(version: 2026_12_01_000003) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "api_keys", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.string "token_digest", null: false
    t.string "token_prefix", null: false
    t.boolean "read_only", default: false, null: false
    t.datetime "expires_at"
    t.datetime "revoked_at"
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_api_keys_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_keys_on_user_id"
  end

  create_table "leases", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.string "hostname"
    t.text "note"
    t.inet "ipv4_address", null: false
    t.macaddr "mac_address", null: false
    t.datetime "expires_at", null: false
    t.datetime "paused_at"
    t.string "request_id"
    t.bigint "api_key_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["api_key_id"], name: "index_leases_on_api_key_id"
    t.index ["expires_at"], name: "index_leases_on_expires_at"
    t.index ["ipv4_address"], name: "index_leases_on_ipv4_address", unique: true
    t.index ["mac_address"], name: "index_leases_on_mac_address", unique: true
    t.index ["request_id"], name: "index_leases_on_request_id", unique: true
    t.index ["user_id"], name: "index_leases_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email"
    t.string "username"
    t.string "name"
    t.string "oidc_sub"
    t.boolean "admin", default: false, null: false
    t.boolean "local", default: false, null: false
    t.datetime "last_login_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "lower((email)::text)", name: "index_users_on_lower_email", unique: true
    t.index ["oidc_sub"], name: "index_users_on_oidc_sub", unique: true
    t.index ["username"], name: "index_users_on_username"
  end

  add_foreign_key "api_keys", "users", on_delete: :cascade
  add_foreign_key "leases", "api_keys", on_delete: :nullify
  add_foreign_key "leases", "users", on_delete: :cascade
end
