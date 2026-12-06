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

ActiveRecord::Schema[8.1].define(version: 2026_12_06_000001) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "advisors", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "circle_id", null: false
    t.string "name", null: false
    t.string "title"
    t.string "phone"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["circle_id"], name: "index_advisors_on_circle_id"
  end

  create_table "audit_logs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "actor_id"
    t.string "actor_name"
    t.uuid "circle_id"
    t.string "action", null: false
    t.string "target_type"
    t.uuid "target_id"
    t.jsonb "detail", default: {}, null: false
    t.string "operator_name"
    t.datetime "created_at", null: false
    t.index ["actor_id"], name: "index_audit_logs_on_actor_id"
    t.index ["circle_id"], name: "index_audit_logs_on_circle_id"
    t.index ["created_at"], name: "index_audit_logs_on_created_at"
    t.index ["target_type", "target_id"], name: "index_audit_logs_on_target_type_and_target_id"
  end

  create_table "circle_blocks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "circle_id", null: false
    t.uuid "user_id", null: false
    t.uuid "blocked_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["blocked_by_id"], name: "index_circle_blocks_on_blocked_by_id"
    t.index ["circle_id", "user_id"], name: "index_circle_blocks_on_circle_id_and_user_id", unique: true
    t.index ["circle_id"], name: "index_circle_blocks_on_circle_id"
    t.index ["user_id"], name: "index_circle_blocks_on_user_id"
  end

  create_table "circles", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "short_name", limit: 10
    t.string "room_number"
    t.string "status", default: "active", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_circles_on_name"
  end

  create_table "document_versions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "document_id", null: false
    t.integer "number", null: false
    t.string "kind", null: false
    t.jsonb "content", default: {}, null: false
    t.text "message"
    t.string "template_set", null: false
    t.uuid "author_id"
    t.string "author_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["author_id"], name: "index_document_versions_on_author_id"
    t.index ["document_id", "number"], name: "index_document_versions_on_document_id_and_number", unique: true
    t.index ["document_id"], name: "index_document_versions_on_document_id"
  end

  create_table "documents", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "circle_id", null: false
    t.uuid "created_by_id"
    t.string "kind", null: false
    t.uuid "event_id"
    t.jsonb "autosave"
    t.uuid "autosave_author_id"
    t.datetime "autosave_at"
    t.datetime "confirmed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "autosave_base_version"
    t.index ["autosave_author_id"], name: "index_documents_on_autosave_author_id"
    t.index ["circle_id", "kind"], name: "index_documents_on_circle_id_and_kind"
    t.index ["circle_id"], name: "index_documents_on_circle_id"
    t.index ["created_by_id"], name: "index_documents_on_created_by_id"
    t.index ["event_id"], name: "index_documents_on_event_id"
  end

  create_table "events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "circle_id", null: false
    t.uuid "created_by_id"
    t.string "name"
    t.datetime "start_at"
    t.datetime "end_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["circle_id"], name: "index_events_on_circle_id"
    t.index ["created_by_id"], name: "index_events_on_created_by_id"
  end

  create_table "join_requests", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "circle_id", null: false
    t.uuid "user_id", null: false
    t.string "status", default: "pending", null: false
    t.uuid "decided_by_id"
    t.datetime "decided_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["circle_id", "user_id"], name: "index_join_requests_on_circle_id_and_user_id"
    t.index ["circle_id"], name: "index_join_requests_on_circle_id"
    t.index ["decided_by_id"], name: "index_join_requests_on_decided_by_id"
    t.index ["user_id"], name: "index_join_requests_on_user_id"
  end

  create_table "memberships", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "circle_id", null: false
    t.uuid "user_id", null: false
    t.datetime "joined_at", null: false
    t.datetime "withdrawn_at"
    t.string "entry_form", default: "not_yet", null: false
    t.string "withdrawal_form", default: "not_applicable", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["circle_id", "user_id"], name: "index_memberships_one_active_per_user", unique: true, where: "(withdrawn_at IS NULL)"
    t.index ["circle_id"], name: "index_memberships_on_circle_id"
    t.index ["user_id"], name: "index_memberships_on_user_id"
  end

  create_table "officers", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "circle_id", null: false
    t.uuid "membership_id", null: false
    t.string "kind", null: false
    t.string "title"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["circle_id", "kind"], name: "index_officers_on_circle_id_and_kind"
    t.index ["circle_id"], name: "index_officers_on_circle_id"
    t.index ["membership_id"], name: "index_officers_on_membership_id"
  end

  create_table "settings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "key", null: false
    t.string "value", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_settings_on_key", unique: true
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "entra_oid", null: false
    t.string "email", null: false
    t.string "student_id"
    t.string "name"
    t.string "phone"
    t.integer "graduation_year"
    t.boolean "keep_after_graduation"
    t.datetime "suspended_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email"
    t.index ["entra_oid"], name: "index_users_on_entra_oid", unique: true
    t.index ["student_id"], name: "index_users_on_student_id", unique: true
    t.check_constraint "student_id::text ~ '^[0-9]{7}$'::text", name: "users_student_id_format"
  end

  create_table "version_people", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "document_version_id", null: false
    t.string "list", null: false
    t.integer "position", null: false
    t.uuid "user_id"
    t.string "student_id"
    t.string "name"
    t.jsonb "extra", default: {}, null: false
    t.boolean "anonymized", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_version_id", "list", "position"], name: "idx_on_document_version_id_list_position_f6b2a4476d"
    t.index ["document_version_id"], name: "index_version_people_on_document_version_id"
    t.index ["user_id"], name: "index_version_people_on_user_id"
  end

  add_foreign_key "advisors", "circles"
  add_foreign_key "audit_logs", "circles", on_delete: :nullify
  add_foreign_key "audit_logs", "users", column: "actor_id", on_delete: :nullify
  add_foreign_key "circle_blocks", "circles"
  add_foreign_key "circle_blocks", "users", column: "blocked_by_id", on_delete: :nullify
  add_foreign_key "circle_blocks", "users", on_delete: :cascade
  add_foreign_key "document_versions", "documents", on_delete: :cascade
  add_foreign_key "document_versions", "users", column: "author_id", on_delete: :nullify
  add_foreign_key "documents", "circles"
  add_foreign_key "documents", "events", on_delete: :nullify
  add_foreign_key "documents", "users", column: "autosave_author_id", on_delete: :nullify
  add_foreign_key "documents", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "events", "circles"
  add_foreign_key "events", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "join_requests", "circles"
  add_foreign_key "join_requests", "users", column: "decided_by_id", on_delete: :nullify
  add_foreign_key "join_requests", "users", on_delete: :cascade
  add_foreign_key "memberships", "circles"
  add_foreign_key "memberships", "users", on_delete: :cascade
  add_foreign_key "officers", "circles"
  add_foreign_key "officers", "memberships", on_delete: :cascade
  add_foreign_key "version_people", "document_versions", on_delete: :cascade
  add_foreign_key "version_people", "users", on_delete: :nullify
end
