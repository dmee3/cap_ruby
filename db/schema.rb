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

ActiveRecord::Schema[8.0].define(version: 2026_12_16_230000) do
  create_table "activities", force: :cascade do |t|
    t.integer "user_id"
    t.string "description"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.date "activity_date"
    t.integer "created_by_id"
    t.string "activity_type"
    t.index ["user_id"], name: "index_activities_on_user_id"
  end

  create_table "calendar_donations", force: :cascade do |t|
    t.integer "user_id"
    t.integer "amount"
    t.string "notes"
    t.integer "donation_date"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "donor_name"
    t.integer "season_id"
    t.integer "calendar_fundraiser_id"
    t.index ["calendar_fundraiser_id"], name: "index_calendar_donations_on_calendar_fundraiser_id"
    t.index ["season_id"], name: "index_calendar_donations_on_season_id"
    t.index ["user_id"], name: "index_calendar_donations_on_user_id"
  end

  create_table "calendar_fundraisers", force: :cascade do |t|
    t.integer "user_id"
    t.integer "season_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["season_id"], name: "index_calendar_fundraisers_on_season_id"
    t.index ["user_id"], name: "index_calendar_fundraisers_on_user_id"
  end

  create_table "conflict_statuses", force: :cascade do |t|
    t.string "name"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "conflicts", force: :cascade do |t|
    t.integer "user_id"
    t.datetime "start_date", precision: nil
    t.datetime "end_date", precision: nil
    t.text "reason"
    t.integer "status_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.datetime "deleted_at", precision: nil
    t.integer "season_id"
    t.index ["season_id"], name: "index_conflicts_on_season_id"
    t.index ["status_id"], name: "index_conflicts_on_status_id"
    t.index ["user_id"], name: "index_conflicts_on_user_id"
  end

  create_table "default_schedule_entries", force: :cascade do |t|
    t.integer "season_id", null: false
    t.string "ensemble", null: false
    t.string "section_group", null: false
    t.string "vet_status", null: false
    t.date "pay_date", null: false
    t.integer "amount_cents", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["season_id", "ensemble", "section_group", "vet_status", "pay_date"], name: "index_default_schedule_entries_on_combination_and_date", unique: true
    t.index ["season_id"], name: "index_default_schedule_entries_on_season_id"
  end

  create_table "events", force: :cascade do |t|
    t.integer "season_id"
    t.string "name"
    t.datetime "start_date", precision: nil
    t.datetime "end_date", precision: nil
    t.index ["season_id"], name: "index_events_on_season_id"
  end

  create_table "inventory_categories", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "inventory_email_rules", force: :cascade do |t|
    t.integer "mail_to_user_id"
    t.integer "inventory_item_id"
    t.integer "threshold"
    t.string "operator"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["inventory_item_id"], name: "index_inventory_email_rules_on_inventory_item_id"
    t.index ["mail_to_user_id"], name: "index_inventory_email_rules_on_mail_to_user_id"
  end

  create_table "inventory_items", force: :cascade do |t|
    t.string "name"
    t.integer "quantity"
    t.integer "inventory_category_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_inventory_items_on_deleted_at"
    t.index ["inventory_category_id"], name: "index_inventory_items_on_inventory_category_id"
  end

  create_table "inventory_transactions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id"
    t.date "performed_on"
    t.integer "inventory_item_id"
    t.integer "previous_quantity"
    t.integer "change"
    t.index ["inventory_item_id"], name: "index_inventory_transactions_on_inventory_item_id"
    t.index ["user_id"], name: "index_inventory_transactions_on_user_id"
  end

  create_table "oauth_access_grants", force: :cascade do |t|
    t.integer "resource_owner_id", null: false
    t.integer "application_id", null: false
    t.string "token", null: false
    t.integer "expires_in", null: false
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "revoked_at"
    t.string "code_challenge"
    t.string "code_challenge_method"
    t.index ["application_id"], name: "index_oauth_access_grants_on_application_id"
    t.index ["resource_owner_id"], name: "index_oauth_access_grants_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_grants_on_token", unique: true
  end

  create_table "oauth_access_tokens", force: :cascade do |t|
    t.integer "resource_owner_id", null: false
    t.integer "application_id", null: false
    t.string "token", null: false
    t.string "refresh_token"
    t.integer "expires_in"
    t.string "scopes"
    t.datetime "created_at", null: false
    t.datetime "revoked_at"
    t.string "previous_refresh_token", default: "", null: false
    t.datetime "signed_in_at"
    t.index ["application_id"], name: "index_oauth_access_tokens_on_application_id"
    t.index ["refresh_token"], name: "index_oauth_access_tokens_on_refresh_token", unique: true
    t.index ["resource_owner_id"], name: "index_oauth_access_tokens_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_tokens_on_token", unique: true
  end

  create_table "oauth_applications", force: :cascade do |t|
    t.string "name", null: false
    t.string "uid", null: false
    t.string "secret"
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.boolean "confidential", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["uid"], name: "index_oauth_applications_on_uid", unique: true
  end

  create_table "payment_intents", force: :cascade do |t|
    t.integer "amount"
    t.string "stripe_pi_id"
    t.integer "user_id"
    t.integer "season_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["season_id"], name: "index_payment_intents_on_season_id"
    t.index ["user_id"], name: "index_payment_intents_on_user_id"
  end

  create_table "payment_schedule_entries", force: :cascade do |t|
    t.integer "payment_schedule_id"
    t.integer "amount"
    t.date "pay_date"
    t.index ["payment_schedule_id"], name: "index_payment_schedule_entries_on_payment_schedule_id"
  end

  create_table "payment_schedules", force: :cascade do |t|
    t.integer "user_id"
    t.integer "season_id"
    t.index ["season_id"], name: "index_payment_schedules_on_season_id"
    t.index ["user_id"], name: "index_payment_schedules_on_user_id"
  end

  create_table "payment_types", force: :cascade do |t|
    t.string "name"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "payments", force: :cascade do |t|
    t.integer "user_id"
    t.integer "payment_type_id"
    t.integer "amount"
    t.date "date_paid"
    t.string "notes"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.datetime "deleted_at", precision: nil
    t.integer "season_id"
    t.index ["deleted_at"], name: "index_payments_on_deleted_at"
    t.index ["payment_type_id"], name: "index_payments_on_payment_type_id"
    t.index ["season_id"], name: "index_payments_on_season_id"
    t.index ["user_id"], name: "index_payments_on_user_id"
  end

  create_table "seasons", force: :cascade do |t|
    t.string "year"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "conflict_submission_open", default: false
    t.boolean "calendar_fundraiser_enabled", default: false, null: false
  end

  create_table "seasons_users", force: :cascade do |t|
    t.integer "season_id"
    t.integer "user_id"
    t.string "section"
    t.string "ensemble"
    t.string "role", null: false
    t.index ["season_id"], name: "index_seasons_users_on_season_id"
    t.index ["user_id"], name: "index_seasons_users_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "first_name"
    t.string "last_name"
    t.string "email", default: "", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.datetime "deleted_at", precision: nil
    t.string "username"
    t.string "phone"
    t.boolean "inventory_access", default: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at", precision: nil
    t.datetime "remember_created_at", precision: nil
    t.string "public_token"
    t.boolean "whistleblower_recipient", default: false, null: false
    t.index ["deleted_at"], name: "index_users_on_deleted_at"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["public_token"], name: "index_users_on_public_token", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["username"], name: "index_users_on_username", unique: true
  end

  add_foreign_key "calendar_donations", "calendar_fundraisers"
  add_foreign_key "calendar_donations", "seasons"
  add_foreign_key "calendar_fundraisers", "seasons"
  add_foreign_key "calendar_fundraisers", "users"
  add_foreign_key "default_schedule_entries", "seasons"
  add_foreign_key "inventory_items", "inventory_categories"
  add_foreign_key "oauth_access_grants", "oauth_applications", column: "application_id"
  add_foreign_key "oauth_access_grants", "users", column: "resource_owner_id", on_delete: :cascade
  add_foreign_key "oauth_access_tokens", "oauth_applications", column: "application_id"
  add_foreign_key "oauth_access_tokens", "users", column: "resource_owner_id", on_delete: :cascade
end
