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

ActiveRecord::Schema[7.2].define(version: 2026_03_26_112337) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "plpgsql"

  create_table "processing_requests", force: :cascade do |t|
    t.string "idempotency_key", null: false
    t.string "payload_checksum", null: false
    t.string "client_reference", null: false
    t.integer "amount_cents", null: false
    t.string "currency", null: false
    t.integer "status", default: 0, null: false
    t.integer "attempt_count", default: 0, null: false
    t.string "downstream_reference"
    t.text "last_error"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "cancel_requested_at"
    t.integer "lock_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["client_reference"], name: "index_processing_requests_on_client_reference"
    t.index ["downstream_reference"], name: "index_processing_requests_on_downstream_reference", unique: true
    t.index ["idempotency_key"], name: "index_processing_requests_on_idempotency_key", unique: true
    t.index ["status"], name: "index_processing_requests_on_status"
    t.check_constraint "amount_cents > 0", name: "amount_cents_positive"
  end
end
