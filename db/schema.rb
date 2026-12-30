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

ActiveRecord::Schema[7.0].define(version: 2026_12_30_130000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_stat_statements"
  enable_extension "pg_trgm"
  enable_extension "pgcrypto"
  enable_extension "plpgsql"

  create_table "academy_progresses", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.string "module_key", null: false
    t.string "step_key", null: false
    t.datetime "started_at"
    t.datetime "completed_at"
    t.integer "attempts", default: 0, null: false
    t.string "evidence_type"
    t.bigint "evidence_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "user_id", "module_key", "step_key"], name: "index_academy_progress_unique", unique: true
  end

  create_table "access_roles", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "key", null: false
    t.jsonb "areas", default: {}, null: false
    t.jsonb "actions", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "key"], name: "index_access_roles_on_account_id_and_key", unique: true
    t.index ["account_id"], name: "index_access_roles_on_account_id"
  end

  create_table "access_tokens", force: :cascade do |t|
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "token"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["owner_type", "owner_id"], name: "index_access_tokens_on_owner_type_and_owner_id"
    t.index ["token"], name: "index_access_tokens_on_token", unique: true
  end

  create_table "account_blueprints", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.string "status", default: "draft", null: false
    t.jsonb "data", default: {}, null: false
    t.jsonb "messages", default: [], null: false
    t.jsonb "result", default: {}, null: false
    t.datetime "built_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status"], name: "index_account_blueprints_on_account_id_and_status"
  end

  create_table "account_users", force: :cascade do |t|
    t.bigint "account_id"
    t.bigint "user_id"
    t.integer "role", default: 0
    t.bigint "inviter_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.datetime "active_at", precision: nil
    t.integer "availability", default: 0, null: false
    t.boolean "auto_offline", default: true, null: false
    t.bigint "custom_role_id"
    t.bigint "agent_contact_id"
    t.bigint "access_role_id"
    t.jsonb "field_profile", default: {}, null: false
    t.string "phone"
    t.bigint "price_list_id"
    t.string "erp_seller_id"
    t.index ["access_role_id"], name: "index_account_users_on_access_role_id"
    t.index ["account_id", "erp_seller_id"], name: "index_account_users_on_erp_seller_id", unique: true, where: "(erp_seller_id IS NOT NULL)"
    t.index ["account_id", "user_id"], name: "uniq_user_id_per_account_id", unique: true
    t.index ["account_id"], name: "index_account_users_on_account_id"
    t.index ["agent_contact_id"], name: "index_account_users_on_agent_contact_id"
    t.index ["custom_role_id"], name: "index_account_users_on_custom_role_id"
    t.index ["price_list_id"], name: "index_account_users_on_price_list_id"
    t.index ["user_id"], name: "index_account_users_on_user_id"
  end

  create_table "accounts", id: :serial, force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "locale", default: 0
    t.string "domain", limit: 100
    t.string "support_email", limit: 100
    t.bigint "feature_flags", default: 0, null: false
    t.integer "auto_resolve_duration"
    t.jsonb "limits", default: {}
    t.jsonb "custom_attributes", default: {}
    t.integer "status", default: 0
    t.integer "parent_account_id"
    t.index ["parent_account_id"], name: "index_accounts_on_parent_account_id"
    t.index ["status"], name: "index_accounts_on_status"
  end

  create_table "action_mailbox_inbound_emails", force: :cascade do |t|
    t.integer "status", default: 0, null: false
    t.string "message_id", null: false
    t.string "message_checksum", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["message_id", "message_checksum"], name: "index_action_mailbox_inbound_emails_uniqueness", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", precision: nil, null: false
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "agent_bot_inboxes", force: :cascade do |t|
    t.integer "inbox_id"
    t.integer "agent_bot_id"
    t.integer "status", default: 0
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "account_id"
  end

  create_table "agent_bots", force: :cascade do |t|
    t.string "name"
    t.string "description"
    t.string "outgoing_url"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "account_id"
    t.integer "bot_type", default: 0
    t.jsonb "bot_config", default: {}
    t.index ["account_id"], name: "index_agent_bots_on_account_id"
  end

  create_table "agent_demo_chats", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "agent_demo_link_id", null: false
    t.bigint "conversation_id"
    t.bigint "contact_id"
    t.string "token", null: false
    t.string "ip_digest"
    t.jsonb "state", default: {}, null: false
    t.integer "messages_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_agent_demo_chats_on_account_id"
    t.index ["agent_demo_link_id"], name: "index_agent_demo_chats_on_agent_demo_link_id"
    t.index ["contact_id"], name: "index_agent_demo_chats_on_contact_id"
    t.index ["conversation_id"], name: "index_agent_demo_chats_on_conversation_id"
    t.index ["token"], name: "index_agent_demo_chats_on_token", unique: true
  end

  create_table "agent_demo_links", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "tracking_template_id", null: false
    t.bigint "created_by_id"
    t.string "name", null: false
    t.string "token", null: false
    t.datetime "expires_at", null: false
    t.integer "max_messages", default: 40, null: false
    t.integer "daily_chats", default: 30, null: false
    t.boolean "active", default: true, null: false
    t.integer "opens_count", default: 0, null: false
    t.integer "chats_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_agent_demo_links_on_account_id"
    t.index ["created_by_id"], name: "index_agent_demo_links_on_created_by_id"
    t.index ["token"], name: "index_agent_demo_links_on_token", unique: true
    t.index ["tracking_template_id"], name: "index_agent_demo_links_on_tracking_template_id"
  end

  create_table "agent_test_batches", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "created_by_id"
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "tracking_template_id"
    t.date "day"
    t.index ["account_id"], name: "index_agent_test_batches_on_account_id"
    t.index ["created_by_id"], name: "index_agent_test_batches_on_created_by_id"
    t.index ["tracking_template_id", "day"], name: "index_agent_test_batches_on_tracking_template_id_and_day"
    t.index ["tracking_template_id"], name: "index_agent_test_batches_on_tracking_template_id"
  end

  create_table "agent_test_cases", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "agent_test_batch_id", null: false
    t.string "name", null: false
    t.jsonb "messages", default: [], null: false
    t.text "expected"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "origin", default: "correction", null: false
    t.text "bad_reply"
    t.jsonb "variables", default: {}, null: false
    t.index ["account_id"], name: "index_agent_test_cases_on_account_id"
    t.index ["agent_test_batch_id"], name: "index_agent_test_cases_on_agent_test_batch_id"
  end

  create_table "agent_test_logs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "tracking_template_id"
    t.bigint "user_id"
    t.bigint "conversation_id"
    t.bigint "message_id"
    t.string "engine", null: false
    t.string "kind", null: false
    t.text "feedback"
    t.text "reply"
    t.jsonb "diagnosis", default: {}, null: false
    t.bigint "motor2_report_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "status", default: "pending", null: false
    t.bigint "agent_test_case_id"
    t.jsonb "retest", default: {}, null: false
    t.text "note"
    t.text "dismissed_reason"
    t.index ["account_id", "created_at"], name: "index_agent_test_logs_on_account_id_and_created_at"
    t.index ["account_id"], name: "index_agent_test_logs_on_account_id"
    t.index ["tracking_template_id"], name: "index_agent_test_logs_on_tracking_template_id"
    t.index ["user_id"], name: "index_agent_test_logs_on_user_id"
  end

  create_table "agent_test_runs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "agent_test_batch_id", null: false
    t.bigint "tracking_template_id", null: false
    t.bigint "created_by_id"
    t.string "status", default: "queued", null: false
    t.integer "total", default: 0, null: false
    t.integer "passed", default: 0, null: false
    t.jsonb "results", default: [], null: false
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "case_ids", default: [], null: false
    t.string "label"
    t.string "error"
    t.string "seleccion"
    t.index ["account_id"], name: "index_agent_test_runs_on_account_id"
    t.index ["agent_test_batch_id"], name: "index_agent_test_runs_on_agent_test_batch_id"
    t.index ["created_by_id"], name: "index_agent_test_runs_on_created_by_id"
    t.index ["tracking_template_id"], name: "index_agent_test_runs_on_tracking_template_id"
  end

  create_table "ai_agent_attachments", force: :cascade do |t|
    t.bigint "tracking_template_id"
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "tracking_campaign_id"
    t.jsonb "rules", default: {}, null: false
    t.index ["account_id"], name: "index_ai_agent_attachments_on_account_id"
    t.index ["tracking_campaign_id", "name"], name: "index_ai_agent_attachments_on_campaign_and_name", unique: true
    t.index ["tracking_campaign_id"], name: "index_ai_agent_attachments_on_tracking_campaign_id"
    t.index ["tracking_template_id", "name"], name: "index_ai_agent_attachments_on_template_and_name", unique: true
    t.index ["tracking_template_id"], name: "index_ai_agent_attachments_on_tracking_template_id"
  end

  create_table "ai_follow_up_presets", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "created_by_id"
    t.string "name", null: false
    t.text "objective", null: false
    t.text "instructions"
    t.integer "max_attempts", default: 3, null: false
    t.integer "interval_value", default: 1, null: false
    t.string "interval_unit", default: "days", null: false
    t.string "on_finish", default: "notify", null: false
    t.string "template_name"
    t.string "template_language"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, lower((name)::text)", name: "index_ai_follow_up_presets_on_account_and_name", unique: true
    t.index ["account_id"], name: "index_ai_follow_up_presets_on_account_id"
    t.index ["created_by_id"], name: "index_ai_follow_up_presets_on_created_by_id"
  end

  create_table "ai_follow_ups", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "contact_id"
    t.bigint "case_ticket_id"
    t.bigint "created_by_id"
    t.text "objective", null: false
    t.text "instructions"
    t.string "status", default: "active", null: false
    t.datetime "next_run_at"
    t.integer "max_attempts", default: 3, null: false
    t.integer "attempts", default: 0, null: false
    t.integer "interval_value", default: 1, null: false
    t.string "interval_unit", default: "days", null: false
    t.string "on_finish", default: "notify", null: false
    t.string "time_zone"
    t.text "outcome"
    t.text "last_error"
    t.jsonb "log", default: [], null: false
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "template_name"
    t.string "template_language"
    t.index ["account_id"], name: "index_ai_follow_ups_on_account_id"
    t.index ["case_ticket_id"], name: "index_ai_follow_ups_on_case_ticket_id"
    t.index ["contact_id"], name: "index_ai_follow_ups_on_contact_id"
    t.index ["conversation_id"], name: "index_ai_follow_ups_live_per_conversation", unique: true, where: "((status)::text = ANY ((ARRAY['active'::character varying, 'paused'::character varying])::text[]))"
    t.index ["conversation_id"], name: "index_ai_follow_ups_on_conversation_id"
    t.index ["created_by_id"], name: "index_ai_follow_ups_on_created_by_id"
    t.index ["status", "next_run_at"], name: "index_ai_follow_ups_on_status_and_next_run_at"
  end

  create_table "ai_usage_daily", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.date "day", null: false
    t.string "source", null: false
    t.string "model", default: "", null: false
    t.integer "calls", default: 0, null: false
    t.bigint "prompt_tokens", default: 0, null: false
    t.bigint "completion_tokens", default: 0, null: false
    t.decimal "cost_usd", precision: 12, scale: 4, default: "0.0", null: false
    t.index ["account_id", "day", "source", "model"], name: "index_ai_usage_daily_unique", unique: true
  end

  create_table "applied_slas", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "sla_policy_id", null: false
    t.bigint "conversation_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "sla_status", default: 0
    t.index ["account_id", "sla_policy_id", "conversation_id"], name: "index_applied_slas_on_account_sla_policy_conversation", unique: true
    t.index ["account_id"], name: "index_applied_slas_on_account_id"
    t.index ["conversation_id"], name: "index_applied_slas_on_conversation_id"
    t.index ["sla_policy_id"], name: "index_applied_slas_on_sla_policy_id"
  end

  create_table "appointment_type_hosts", force: :cascade do |t|
    t.bigint "appointment_type_id", null: false
    t.bigint "user_id", null: false
    t.jsonb "catalog_item_ids", default: [], null: false
    t.integer "weight", default: 1, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["appointment_type_id", "user_id"], name: "index_appointment_type_hosts_unique", unique: true
    t.index ["appointment_type_id"], name: "index_appointment_type_hosts_on_appointment_type_id"
    t.index ["user_id"], name: "index_appointment_type_hosts_on_user_id"
  end

  create_table "appointment_types", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "description"
    t.string "color"
    t.boolean "active", default: true, null: false
    t.string "duration_mode", default: "fixed", null: false
    t.integer "minutes", default: 60, null: false
    t.jsonb "catalog_item_ids", default: [], null: false
    t.string "modality", default: "in_person", null: false
    t.string "location"
    t.string "assignment", default: "any", null: false
    t.boolean "customer_chooses", default: false, null: false
    t.text "policy"
    t.jsonb "reminder", default: {}, null: false
    t.jsonb "rules", default: {}, null: false
    t.jsonb "deposit", default: {}, null: false
    t.jsonb "resource_ids", default: [], null: false
    t.string "public_token", null: false
    t.boolean "public", default: false, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_appointment_types_on_account_id"
    t.index ["public_token"], name: "index_appointment_types_on_public_token", unique: true
  end

  create_table "article_feedbacks", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "portal_id", null: false
    t.bigint "article_id", null: false
    t.bigint "user_id"
    t.string "voter_key", null: false
    t.string "value", null: false
    t.text "reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["article_id", "voter_key"], name: "index_article_feedbacks_on_article_id_and_voter_key", unique: true
    t.index ["portal_id", "value"], name: "index_article_feedbacks_on_portal_id_and_value"
  end

  create_table "articles", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "portal_id", null: false
    t.integer "category_id"
    t.integer "folder_id"
    t.string "title"
    t.text "description"
    t.text "content"
    t.integer "status"
    t.integer "views"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "author_id"
    t.bigint "associated_article_id"
    t.jsonb "meta", default: {}
    t.string "slug", null: false
    t.integer "position"
    t.string "locale", default: "en", null: false
    t.index ["associated_article_id"], name: "index_articles_on_associated_article_id"
    t.index ["author_id"], name: "index_articles_on_author_id"
    t.index ["slug"], name: "index_articles_on_slug", unique: true
  end

  create_table "assistant_guide_gaps", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.text "question", null: false
    t.string "normalized", null: false
    t.text "answer"
    t.string "page"
    t.string "guide_key"
    t.string "reason", null: false
    t.string "status", default: "pending", null: false
    t.integer "occurrences", default: 1, null: false
    t.string "resolution_note"
    t.datetime "last_asked_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "normalized", "reason", "status"], name: "index_assistant_guide_gaps_dedupe"
    t.index ["account_id"], name: "index_assistant_guide_gaps_on_account_id"
    t.index ["status", "last_asked_at"], name: "index_assistant_guide_gaps_on_status_and_last_asked_at"
    t.index ["user_id"], name: "index_assistant_guide_gaps_on_user_id"
  end

  create_table "assistant_threads", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.jsonb "messages", default: [], null: false
    t.boolean "archived", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "user_id", "archived"], name: "index_assistant_threads_on_account_id_and_user_id_and_archived"
    t.index ["account_id"], name: "index_assistant_threads_on_account_id"
    t.index ["user_id"], name: "index_assistant_threads_on_user_id"
  end

  create_table "attachments", id: :serial, force: :cascade do |t|
    t.integer "file_type", default: 0
    t.string "external_url"
    t.float "coordinates_lat", default: 0.0
    t.float "coordinates_long", default: 0.0
    t.integer "message_id", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "fallback_title"
    t.string "extension"
    t.index ["account_id"], name: "index_attachments_on_account_id"
    t.index ["message_id"], name: "index_attachments_on_message_id"
  end

  create_table "audits", force: :cascade do |t|
    t.bigint "auditable_id"
    t.string "auditable_type"
    t.bigint "associated_id"
    t.string "associated_type"
    t.bigint "user_id"
    t.string "user_type"
    t.string "username"
    t.string "action"
    t.jsonb "audited_changes"
    t.integer "version", default: 0
    t.string "comment"
    t.string "remote_address"
    t.string "request_uuid"
    t.datetime "created_at", precision: nil
    t.index ["associated_type", "associated_id"], name: "associated_index"
    t.index ["auditable_type", "auditable_id", "version"], name: "auditable_index"
    t.index ["created_at"], name: "index_audits_on_created_at"
    t.index ["request_uuid"], name: "index_audits_on_request_uuid"
    t.index ["user_id", "user_type"], name: "user_index"
  end

  create_table "automation_rules", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "description"
    t.string "event_name", null: false
    t.jsonb "conditions", default: "{}", null: false
    t.jsonb "actions", default: "{}", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "active", default: true, null: false
    t.index ["account_id"], name: "index_automation_rules_on_account_id"
  end

  create_table "bi_dashboards", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.string "name", null: false
    t.string "area", default: "free", null: false
    t.string "shared", default: "all", null: false
    t.jsonb "access_role_ids", default: [], null: false
    t.jsonb "filters", default: {}, null: false
    t.string "template_key"
    t.integer "position", default: 0, null: false
    t.jsonb "sections", default: [], null: false
    t.jsonb "stats", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_bi_dashboards_on_account_id"
  end

  create_table "bi_indicator_checks", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "bi_indicator_id", null: false
    t.jsonb "value", default: {}, null: false
    t.string "color", null: false
    t.boolean "fired", default: false, null: false
    t.text "diagnosis"
    t.datetime "created_at", null: false
    t.index ["bi_indicator_id", "created_at"], name: "index_bi_indicator_checks_on_bi_indicator_id_and_created_at"
  end

  create_table "bi_indicators", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "bi_dashboard_id", null: false
    t.string "title", null: false
    t.string "area", default: "sales", null: false
    t.string "kind", default: "metric", null: false
    t.jsonb "spec", default: {}, null: false
    t.jsonb "companion_spec"
    t.jsonb "control"
    t.string "state", default: "learning", null: false
    t.date "learning_until"
    t.boolean "pinned", default: false, null: false
    t.string "section"
    t.string "size", default: "medium", null: false
    t.boolean "verified", default: true, null: false
    t.integer "position", default: 0, null: false
    t.string "last_color"
    t.jsonb "last_result", default: {}, null: false
    t.datetime "last_checked_at"
    t.datetime "last_alert_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "last_checked_at"], name: "index_bi_indicators_on_account_id_and_last_checked_at"
    t.index ["bi_dashboard_id"], name: "index_bi_indicators_on_bi_dashboard_id"
  end

  create_table "bi_interventions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "bi_indicator_id", null: false
    t.string "action", null: false
    t.string "status", default: "proposed", null: false
    t.string "color"
    t.jsonb "payload", default: {}, null: false
    t.text "diagnosis"
    t.bigint "decided_by_id"
    t.datetime "decided_at"
    t.jsonb "result", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_bi_interventions_on_account_id"
    t.index ["bi_indicator_id", "status"], name: "index_bi_interventions_on_bi_indicator_id_and_status"
    t.index ["bi_indicator_id"], name: "index_bi_interventions_on_bi_indicator_id"
  end

  create_table "bi_requests", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.text "question", null: false
    t.string "case_kind", default: "B", null: false
    t.text "missing"
    t.string "source", default: "dali", null: false
    t.string "status", default: "new", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_bi_requests_on_account_id"
  end

  create_table "bi_snapshots", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "metric", null: false
    t.date "taken_on", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["account_id", "metric", "taken_on"], name: "index_bi_snapshots_on_account_id_and_metric_and_taken_on", unique: true
  end

  create_table "booking_resources", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "kind"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_booking_resources_on_account_id"
  end

  create_table "booking_schedules", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.bigint "booking_resource_id"
    t.jsonb "weekly", default: {}, null: false
    t.jsonb "exceptions", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "user_id"], name: "index_booking_schedules_user", unique: true, where: "(user_id IS NOT NULL)"
    t.index ["account_id"], name: "index_booking_schedules_on_account_id"
    t.index ["user_id"], name: "index_booking_schedules_on_user_id"
  end

  create_table "booking_waitlist_entries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "appointment_type_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "user_id"
    t.date "from_date"
    t.date "to_date"
    t.string "note"
    t.integer "status", default: 0, null: false
    t.datetime "offered_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_booking_waitlist_entries_on_account_id"
    t.index ["appointment_type_id"], name: "index_booking_waitlist_entries_on_appointment_type_id"
    t.index ["contact_id"], name: "index_booking_waitlist_entries_on_contact_id"
  end

  create_table "calls", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "message_id"
    t.bigint "accepted_by_agent_id"
    t.string "provider_call_id", null: false
    t.integer "provider", default: 1, null: false
    t.integer "direction", null: false
    t.string "status", default: "ringing", null: false
    t.datetime "started_at"
    t.integer "duration_seconds"
    t.string "end_reason"
    t.jsonb "meta", default: {}, null: false
    t.jsonb "ring_state", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "contact_id"], name: "index_calls_on_account_id_and_contact_id"
    t.index ["account_id", "conversation_id"], name: "index_calls_on_account_id_and_conversation_id"
    t.index ["account_id", "created_at"], name: "index_calls_on_account_id_and_created_at"
    t.index ["message_id"], name: "index_calls_on_message_id"
    t.index ["provider", "created_at"], name: "index_calls_ringing_on_provider_and_created_at", where: "((status)::text = 'ringing'::text)"
    t.index ["provider", "provider_call_id"], name: "index_calls_on_provider_and_provider_call_id", unique: true
  end

  create_table "campaigns", force: :cascade do |t|
    t.integer "display_id", null: false
    t.string "title", null: false
    t.text "description"
    t.text "message", null: false
    t.integer "sender_id"
    t.boolean "enabled", default: true
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.jsonb "trigger_rules", default: {}
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "campaign_type", default: 0, null: false
    t.integer "campaign_status", default: 0, null: false
    t.jsonb "audience", default: []
    t.datetime "scheduled_at", precision: nil
    t.boolean "trigger_only_during_business_hours", default: false
    t.index ["account_id"], name: "index_campaigns_on_account_id"
    t.index ["campaign_status"], name: "index_campaigns_on_campaign_status"
    t.index ["campaign_type"], name: "index_campaigns_on_campaign_type"
    t.index ["inbox_id"], name: "index_campaigns_on_inbox_id"
    t.index ["scheduled_at"], name: "index_campaigns_on_scheduled_at"
  end

  create_table "canned_response_audits", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "status", default: "running", null: false
    t.jsonb "stats", default: {}, null: false
    t.string "error"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_canned_response_audits_on_account_id"
  end

  create_table "canned_response_findings", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "canned_response_id", null: false
    t.integer "other_canned_response_id"
    t.string "kind", null: false
    t.string "severity", default: "medium", null: false
    t.string "status", default: "open", null: false
    t.float "similarity"
    t.jsonb "details", default: {}, null: false
    t.string "digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status"], name: "index_canned_response_findings_on_account_id_and_status"
    t.index ["account_id"], name: "index_canned_response_findings_on_account_id"
    t.index ["canned_response_id"], name: "index_canned_response_findings_on_canned_response_id"
    t.index ["other_canned_response_id"], name: "index_canned_response_findings_on_other_canned_response_id"
  end

  create_table "canned_response_fixes", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "canned_response_id"
    t.integer "user_id"
    t.string "status", default: "running", null: false
    t.string "source_digest"
    t.jsonb "proposal", default: {}, null: false
    t.jsonb "checks", default: {}, null: false
    t.string "error"
    t.jsonb "result", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "kind", default: "oversize", null: false
    t.bigint "finding_id"
    t.jsonb "source_ids", default: [], null: false
    t.jsonb "source_digests", default: {}, null: false
    t.jsonb "input", default: {}, null: false
    t.jsonb "snapshot", default: [], null: false
    t.string "batch"
    t.datetime "undone_at"
    t.index ["account_id", "status"], name: "index_canned_response_fixes_on_account_id_and_status"
    t.index ["account_id"], name: "index_canned_response_fixes_on_account_id"
    t.index ["batch"], name: "index_canned_response_fixes_on_batch"
    t.index ["canned_response_id"], name: "index_canned_response_fixes_on_canned_response_id"
    t.index ["finding_id"], name: "index_canned_response_fixes_on_finding_id"
    t.index ["user_id"], name: "index_canned_response_fixes_on_user_id"
  end

  create_table "canned_responses", id: :serial, force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "short_code"
    t.text "content"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.text "content_prompts"
    t.boolean "content_full", default: false, null: false
    t.boolean "url_content", default: false, null: false
    t.text "url_short_code"
    t.boolean "menu", default: false, null: false
    t.bigint "opcion", default: 0, null: false
    t.boolean "content_is_prompt", default: false, null: false
    t.string "embedding_status"
    t.string "embedding_error"
    t.datetime "embedded_at"
    t.string "kind", default: "general", null: false
  end

  create_table "case_ai_configs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.boolean "enabled", default: false, null: false
    t.jsonb "modes", default: {}, null: false
    t.string "model_override"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_case_ai_configs_on_account_id", unique: true
  end

  create_table "case_categories", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "parent_id"
    t.string "name", null: false
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "case_type_id"
    t.index ["account_id", "position"], name: "index_case_categories_on_account_id_and_position"
    t.index ["case_type_id"], name: "index_case_categories_on_case_type_id"
    t.index ["parent_id"], name: "index_case_categories_on_parent_id"
  end

  create_table "case_events", force: :cascade do |t|
    t.bigint "case_ticket_id", null: false
    t.bigint "account_id", null: false
    t.bigint "actor_id"
    t.integer "event_type", null: false
    t.integer "origin", null: false
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.bigint "case_task_id"
    t.index ["account_id", "created_at"], name: "index_case_events_on_account_id_and_created_at"
    t.index ["account_id", "event_type"], name: "index_case_events_on_account_id_and_event_type"
    t.index ["case_task_id"], name: "index_case_events_on_case_task_id"
    t.index ["case_ticket_id", "event_type"], name: "index_case_events_on_case_ticket_id_and_event_type"
    t.index ["payload"], name: "index_case_events_on_payload", using: :gin
  end

  create_table "case_folio_configs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.boolean "enabled", default: true, null: false
    t.string "template", default: "{PREFIX}-{SEQ:5}", null: false
    t.boolean "per_type", default: true, null: false
    t.string "reset_period", default: "never", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_case_folio_configs_on_account_id", unique: true
  end

  create_table "case_folio_counters", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "counter_key", null: false
    t.integer "value", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "counter_key"], name: "index_case_folio_counters_on_account_id_and_counter_key", unique: true
  end

  create_table "case_meeting_participants", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_meeting_id", null: false
    t.bigint "user_id", null: false
    t.string "status", default: "invited", null: false
    t.string "note"
    t.datetime "responded_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_case_meeting_participants_on_account_id"
    t.index ["case_meeting_id", "user_id"], name: "index_meeting_participants_on_meeting_and_user", unique: true
    t.index ["case_meeting_id"], name: "index_case_meeting_participants_on_case_meeting_id"
    t.index ["user_id"], name: "index_case_meeting_participants_on_user_id"
  end

  create_table "case_meeting_series", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_ticket_id", null: false
    t.bigint "case_task_id"
    t.bigint "organizer_id"
    t.bigint "cancelled_by_id"
    t.integer "sequence"
    t.string "title", null: false
    t.text "description"
    t.text "sync_error"
    t.string "recurrence_rule"
    t.string "time_zone"
    t.string "google_event_id"
    t.string "google_calendar_id"
    t.integer "freq", default: 1, null: false
    t.integer "interval", default: 1, null: false
    t.jsonb "by_day", default: [], null: false
    t.datetime "starts_at", null: false
    t.datetime "ends_at", null: false
    t.datetime "until_at"
    t.datetime "cancelled_at"
    t.integer "count"
    t.integer "sync_status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_case_meeting_series_on_account_id"
    t.index ["case_task_id"], name: "index_case_meeting_series_on_case_task_id"
    t.index ["case_ticket_id", "sequence"], name: "index_case_meeting_series_on_ticket_and_sequence"
    t.index ["google_event_id"], name: "index_case_meeting_series_on_google_event_id"
  end

  create_table "case_meetings", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_ticket_id"
    t.bigint "case_task_id"
    t.bigint "case_meeting_series_id"
    t.bigint "organizer_id"
    t.bigint "cancelled_by_id"
    t.bigint "held_by_id"
    t.integer "sequence"
    t.string "title", null: false
    t.text "description"
    t.text "sync_error"
    t.datetime "starts_at", null: false
    t.datetime "ends_at", null: false
    t.string "time_zone"
    t.string "location"
    t.string "meeting_url"
    t.string "google_event_id"
    t.string "google_calendar_id"
    t.integer "status", default: 0, null: false
    t.integer "sync_status", default: 0, null: false
    t.jsonb "attendee_emails", default: [], null: false
    t.boolean "notify_client", default: true, null: false
    t.datetime "reconciled_at"
    t.datetime "cancelled_at"
    t.datetime "held_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "tentative", default: false, null: false
    t.bigint "contact_id"
    t.bigint "organization_id"
    t.boolean "is_visit", default: false, null: false
    t.datetime "on_my_way_at"
    t.datetime "arrived_at"
    t.jsonb "arrival_location", default: {}, null: false
    t.string "cancel_reason"
    t.datetime "participants_reminded_at"
    t.bigint "task_recurrence_id"
    t.bigint "appointment_type_id"
    t.string "booking_source"
    t.bigint "booking_resource_id"
    t.string "deposit_status"
    t.decimal "deposit_amount", precision: 12, scale: 2
    t.string "confirmation_status"
    t.datetime "confirmation_requested_at"
    t.datetime "no_show_at"
    t.index ["account_id", "starts_at"], name: "index_case_meetings_on_account_id_and_starts_at"
    t.index ["account_id", "starts_at"], name: "index_case_meetings_on_visits", where: "is_visit"
    t.index ["appointment_type_id"], name: "index_case_meetings_on_appointment_type_id"
    t.index ["booking_resource_id"], name: "index_case_meetings_on_booking_resource_id"
    t.index ["case_meeting_series_id"], name: "index_case_meetings_on_series_id"
    t.index ["case_task_id"], name: "index_case_meetings_on_case_task_id"
    t.index ["case_ticket_id", "sequence"], name: "index_case_meetings_on_case_ticket_id_and_sequence"
    t.index ["case_ticket_id", "starts_at"], name: "index_case_meetings_on_case_ticket_id_and_starts_at"
    t.index ["contact_id"], name: "index_case_meetings_on_contact_id"
    t.index ["google_event_id"], name: "index_case_meetings_on_google_event_id"
    t.index ["organization_id"], name: "index_case_meetings_on_organization_id"
    t.index ["organizer_id", "starts_at"], name: "index_case_meetings_on_organizer_id_and_starts_at"
    t.index ["starts_at"], name: "index_case_meetings_active_starts_at", where: "(status = ANY (ARRAY[0, 4]))"
    t.index ["task_recurrence_id"], name: "index_case_meetings_on_task_recurrence_id"
  end

  create_table "case_outcome_reasons", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "outcome", null: false
    t.string "label", null: false
    t.integer "position", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "outcome"], name: "index_case_outcome_reasons_on_account_id_and_outcome"
  end

  create_table "case_portals", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "inbox_id"
    t.string "name", null: false
    t.string "slug", null: false
    t.string "custom_domain"
    t.string "locale", default: "es", null: false
    t.boolean "enabled", default: true, null: false
    t.text "intro"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "acuse_template_name"
    t.string "acuse_template_language", default: "es", null: false
    t.index ["account_id"], name: "index_case_portals_on_account_id"
    t.index ["custom_domain"], name: "index_case_portals_on_custom_domain", unique: true, where: "(custom_domain IS NOT NULL)"
    t.index ["inbox_id"], name: "index_case_portals_on_inbox_id"
    t.index ["slug"], name: "index_case_portals_on_slug", unique: true
  end

  create_table "case_rules", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "description"
    t.boolean "active", default: true, null: false
    t.boolean "continue_on_match", default: false, null: false
    t.integer "position", default: 0, null: false
    t.jsonb "conditions", default: [], null: false
    t.jsonb "actions", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "active", "position"], name: "index_case_rules_on_account_id_and_active_and_position"
  end

  create_table "case_services", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "color", default: "#64748b", null: false
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "case_type_id"
    t.index ["account_id", "position"], name: "index_case_services_on_account_id_and_position"
    t.index ["case_type_id"], name: "index_case_services_on_case_type_id"
  end

  create_table "case_settings", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.boolean "itil_enabled", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "reopen_window_days", default: 30, null: false
    t.boolean "reopen_on_customer_reply", default: true, null: false
    t.string "default_currency", limit: 3, default: "MXN", null: false
    t.jsonb "task_priority_weights", default: {}, null: false
    t.bigint "business_summary_user_ids", default: [], null: false, array: true
    t.boolean "quotes_require_opportunity", default: false, null: false
    t.decimal "default_tax_percent", precision: 5, scale: 2, default: "0.0", null: false
    t.jsonb "organization_rules", default: {"customer_on_won"=>true, "customer_on_contract"=>true, "prospect_on_quote_sent"=>false, "prospect_on_opportunity"=>true, "customer_on_quote_accepted"=>false}, null: false
    t.jsonb "company_profile", default: {}, null: false
    t.jsonb "client_portal", default: {}, null: false
    t.jsonb "usage_rules", default: {}, null: false
    t.index ["account_id"], name: "index_case_settings_on_account_id", unique: true
  end

  create_table "case_sla_policies", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_type_id"
    t.integer "ticket_kind"
    t.integer "priority", null: false
    t.integer "first_response_time_target"
    t.integer "resolution_time_target"
    t.boolean "business_hours_only", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "case_type_id", "ticket_kind", "priority"], name: "index_case_sla_policies_unique_scope", unique: true
    t.index ["account_id", "priority"], name: "index_case_sla_policies_on_account_id_and_priority"
  end

  create_table "case_task_client_entries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_task_id", null: false
    t.bigint "case_ticket_id", null: false
    t.bigint "contact_id"
    t.bigint "user_id"
    t.string "kind", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_case_task_client_entries_on_account_id"
    t.index ["case_task_id"], name: "index_case_task_client_entries_on_case_task_id"
    t.index ["case_ticket_id"], name: "index_case_task_client_entries_on_case_ticket_id"
    t.index ["contact_id"], name: "index_case_task_client_entries_on_contact_id"
    t.index ["user_id"], name: "index_case_task_client_entries_on_user_id"
  end

  create_table "case_tasks", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_ticket_id"
    t.bigint "assignee_id"
    t.string "title", null: false
    t.integer "status", default: 0, null: false
    t.datetime "due_at"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "description"
    t.datetime "completed_at"
    t.bigint "completed_by_id"
    t.integer "sequence"
    t.integer "priority", default: 1, null: false
    t.bigint "requester_id"
    t.boolean "milestone", default: false, null: false
    t.integer "estimated_minutes"
    t.date "planned_on"
    t.integer "focus_position"
    t.datetime "focused_at"
    t.bigint "case_type_column_task_id"
    t.bigint "case_type_column_id"
    t.boolean "required", default: false, null: false
    t.bigint "team_id"
    t.bigint "documentation_for_column_id"
    t.bigint "contact_id"
    t.bigint "organization_id"
    t.datetime "cancelled_at"
    t.string "cancel_reason"
    t.integer "audience", default: 0, null: false
    t.boolean "requires_file", default: false, null: false
    t.string "client_status"
    t.bigint "completed_by_contact_id"
    t.bigint "task_recurrence_id"
    t.index ["account_id", "priority"], name: "index_case_tasks_on_account_id_and_priority"
    t.index ["account_id", "status", "due_at"], name: "index_case_tasks_on_account_id_and_status_and_due_at"
    t.index ["account_id"], name: "index_case_tasks_on_account_id"
    t.index ["assignee_id", "planned_on"], name: "index_case_tasks_on_assignee_id_and_planned_on"
    t.index ["assignee_id"], name: "index_case_tasks_on_assignee_id"
    t.index ["case_ticket_id", "audience"], name: "index_case_tasks_on_case_ticket_id_and_audience"
    t.index ["case_ticket_id", "case_type_column_task_id"], name: "index_case_tasks_on_ticket_and_template"
    t.index ["case_ticket_id", "position"], name: "index_case_tasks_on_case_ticket_id_and_position"
    t.index ["case_ticket_id", "sequence"], name: "index_case_tasks_on_case_ticket_id_and_sequence"
    t.index ["case_ticket_id"], name: "index_case_tasks_on_case_ticket_id"
    t.index ["completed_by_id"], name: "index_case_tasks_on_completed_by_id"
    t.index ["contact_id"], name: "index_case_tasks_on_contact_id"
    t.index ["organization_id"], name: "index_case_tasks_on_organization_id"
    t.index ["requester_id"], name: "index_case_tasks_on_requester_id"
    t.index ["task_recurrence_id"], name: "index_case_tasks_on_task_recurrence_id"
  end

  create_table "case_ticket_conversations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_ticket_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "linked_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_case_ticket_conversations_on_account_id"
    t.index ["case_ticket_id", "conversation_id"], name: "idx_case_ticket_conversations_unique", unique: true
    t.index ["case_ticket_id"], name: "index_case_ticket_conversations_on_case_ticket_id"
    t.index ["conversation_id"], name: "index_case_ticket_conversations_on_conversation_id"
    t.index ["linked_by_id"], name: "index_case_ticket_conversations_on_linked_by_id"
  end

  create_table "case_ticket_relations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "ticket_id", null: false
    t.bigint "related_ticket_id", null: false
    t.integer "relation_type", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_case_ticket_relations_on_account_id"
    t.index ["related_ticket_id"], name: "index_case_ticket_relations_on_related_ticket_id"
    t.index ["ticket_id", "related_ticket_id", "relation_type"], name: "index_case_ticket_relations_unique", unique: true
  end

  create_table "case_tickets", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_id"
    t.bigint "conversation_id"
    t.bigint "contact_tracking_id"
    t.bigint "assignee_id"
    t.bigint "team_id"
    t.integer "origin", default: 0, null: false
    t.integer "priority", default: 1, null: false
    t.integer "status", default: 0, null: false
    t.integer "assignee_type", default: 0, null: false
    t.integer "sla_status", default: 0, null: false
    t.string "title", null: false
    t.text "description"
    t.integer "first_response_time_target"
    t.integer "resolution_time_target"
    t.datetime "first_response_at"
    t.datetime "resolved_at"
    t.datetime "closed_at"
    t.jsonb "metadata", default: {}, null: false
    t.jsonb "custom_attributes", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "case_type_id"
    t.string "folio"
    t.integer "ticket_kind", default: 1, null: false
    t.integer "impact"
    t.integer "urgency"
    t.bigint "affected_service_id"
    t.bigint "category_id"
    t.integer "escalation_level", default: 0, null: false
    t.integer "closure_type"
    t.text "closure_cause"
    t.text "closure_solution"
    t.boolean "customer_confirmed", default: false, null: false
    t.bigint "kb_article_id"
    t.integer "sla_paused_minutes", default: 0, null: false
    t.datetime "sla_paused_since"
    t.bigint "requester_id"
    t.bigint "locked_by_id"
    t.datetime "locked_at"
    t.datetime "due_at"
    t.integer "reopen_count", default: 0, null: false
    t.datetime "reopened_at"
    t.bigint "case_type_column_id"
    t.decimal "amount", precision: 14, scale: 2
    t.string "currency", limit: 3
    t.date "expected_close_at"
    t.integer "probability"
    t.integer "outcome"
    t.datetime "outcome_at"
    t.bigint "outcome_reason_id"
    t.text "outcome_note"
    t.date "postponed_until"
    t.bigint "postpone_reason_id"
    t.string "work_address"
    t.decimal "estimated_hours", precision: 6, scale: 2
    t.decimal "actual_hours", precision: 6, scale: 2
    t.boolean "billable", default: false, null: false
    t.string "received_by"
    t.datetime "received_at"
    t.text "conformity_note"
    t.date "project_start_on"
    t.date "project_due_on"
    t.decimal "budget_hours", precision: 8, scale: 2
    t.decimal "budget_amount", precision: 14, scale: 2
    t.integer "progress"
    t.datetime "committed_at"
    t.text "commit_note"
    t.boolean "on_site"
    t.string "report_token"
    t.datetime "report_sent_at"
    t.text "conformity_signature"
    t.bigint "customer_asset_id"
    t.bigint "maintenance_plan_id"
    t.jsonb "visit_response", default: {}, null: false
    t.integer "csat_rating"
    t.text "csat_comment"
    t.datetime "csat_at"
    t.jsonb "external_technician", default: {}, null: false
    t.string "external_token"
    t.datetime "external_token_expires_at"
    t.bigint "organization_id"
    t.datetime "survey_requested_at"
    t.index ["account_id", "case_type_id"], name: "index_case_tickets_on_account_id_and_case_type_id"
    t.index ["account_id", "committed_at"], name: "index_case_tickets_on_account_committed", where: "(committed_at IS NOT NULL)"
    t.index ["account_id", "contact_id"], name: "index_case_tickets_on_account_id_and_contact_id"
    t.index ["account_id", "created_at"], name: "index_case_tickets_on_account_id_and_created_at"
    t.index ["account_id", "due_at"], name: "index_case_tickets_on_account_id_and_due_at"
    t.index ["account_id", "folio"], name: "index_case_tickets_on_account_and_folio", unique: true, where: "(folio IS NOT NULL)"
    t.index ["account_id", "outcome"], name: "index_case_tickets_on_account_id_and_outcome"
    t.index ["account_id", "sla_status"], name: "index_case_tickets_on_account_id_and_sla_status"
    t.index ["account_id", "status"], name: "index_case_tickets_on_account_id_and_status"
    t.index ["account_id", "ticket_kind"], name: "index_case_tickets_on_account_id_and_ticket_kind"
    t.index ["affected_service_id"], name: "index_case_tickets_on_affected_service_id"
    t.index ["assignee_id", "status"], name: "index_case_tickets_on_assignee_id_and_status"
    t.index ["case_type_column_id"], name: "index_case_tickets_on_case_type_column_id"
    t.index ["category_id"], name: "index_case_tickets_on_category_id"
    t.index ["contact_id"], name: "index_case_tickets_on_contact_id"
    t.index ["contact_tracking_id"], name: "index_case_tickets_on_contact_tracking_id"
    t.index ["conversation_id"], name: "index_case_tickets_on_conversation_id"
    t.index ["customer_asset_id"], name: "index_case_tickets_on_customer_asset_id"
    t.index ["external_token"], name: "index_case_tickets_on_external_token", unique: true
    t.index ["kb_article_id"], name: "index_case_tickets_on_kb_article_id"
    t.index ["locked_by_id"], name: "index_case_tickets_on_locked_by_id"
    t.index ["maintenance_plan_id"], name: "index_case_tickets_on_maintenance_plan_id"
    t.index ["metadata"], name: "index_case_tickets_on_metadata", using: :gin
    t.index ["organization_id"], name: "index_case_tickets_on_organization_id"
    t.index ["postponed_until"], name: "index_case_tickets_on_postponed_until", where: "(postponed_until IS NOT NULL)"
    t.index ["project_due_on"], name: "index_case_tickets_on_project_due_on", where: "(project_due_on IS NOT NULL)"
    t.index ["report_token"], name: "index_case_tickets_on_report_token", unique: true
    t.index ["requester_id"], name: "index_case_tickets_on_requester_id"
    t.index ["resolved_at"], name: "index_case_tickets_resolved_at_resolved", where: "(status = 6)"
    t.index ["sla_status"], name: "index_case_tickets_sla_open", where: "((status <> ALL (ARRAY[6, 7, 8])) AND (sla_status = ANY (ARRAY[0, 1])))"
  end

  create_table "case_time_entries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_ticket_id", null: false
    t.bigint "user_id"
    t.datetime "started_at", null: false
    t.datetime "ended_at"
    t.integer "minutes"
    t.integer "source", default: 0, null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "location", default: {}, null: false
    t.bigint "task_report_id"
    t.string "billing"
    t.index ["account_id"], name: "index_case_time_entries_on_account_id"
    t.index ["case_ticket_id"], name: "index_case_time_entries_on_case_ticket_id"
    t.index ["task_report_id"], name: "index_case_time_entries_on_task_report_id"
    t.index ["user_id"], name: "index_case_time_entries_on_user_id"
  end

  create_table "case_type_column_tasks", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_type_column_id", null: false
    t.string "title", null: false
    t.text "description"
    t.boolean "required", default: true, null: false
    t.integer "due_after_hours"
    t.integer "priority", default: 1, null: false
    t.integer "estimated_minutes"
    t.integer "assignee_mode", default: 0, null: false
    t.bigint "assignee_id"
    t.bigint "team_id"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_case_type_column_tasks_on_account_id"
    t.index ["case_type_column_id", "position"], name: "index_column_tasks_on_column_and_position"
    t.index ["case_type_column_id"], name: "index_case_type_column_tasks_on_case_type_column_id"
  end

  create_table "case_type_columns", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_type_id", null: false
    t.string "label", null: false
    t.string "color", default: "#64748b", null: false
    t.integer "position", default: 0, null: false
    t.jsonb "statuses", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "outcome"
    t.integer "probability"
    t.integer "advance_mode", default: 0, null: false
    t.index ["account_id"], name: "index_case_type_columns_on_account_id"
    t.index ["case_type_id", "position"], name: "index_case_type_columns_on_type_and_position"
  end

  create_table "case_type_fields", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_type_id", null: false
    t.string "key", null: false
    t.string "label", null: false
    t.integer "field_type", default: 0, null: false
    t.jsonb "options", default: [], null: false
    t.boolean "required", default: false, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "case_type_id", "position"], name: "index_case_type_fields_on_scope_position"
    t.index ["account_id"], name: "index_case_type_fields_on_account_id"
    t.index ["case_type_id", "key"], name: "index_case_type_fields_unique_key", unique: true
    t.index ["case_type_id"], name: "index_case_type_fields_on_case_type_id"
  end

  create_table "case_types", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "color", default: "#3b82f6", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "prefix", default: "", null: false
    t.boolean "public", default: false, null: false
    t.boolean "itil_enabled", default: false, null: false
    t.integer "case_class", default: 0, null: false
    t.datetime "retired_at"
    t.jsonb "field_settings", default: {}, null: false
    t.index ["account_id", "case_class"], name: "index_case_types_on_account_id_and_case_class"
    t.index ["account_id", "position"], name: "index_case_types_on_account_id_and_position"
  end

  create_table "case_work_logs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_ticket_id", null: false
    t.bigint "user_id"
    t.integer "kind", default: 0, null: false
    t.integer "tag"
    t.text "content"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_case_work_logs_on_account_id"
    t.index ["case_ticket_id"], name: "index_case_work_logs_on_case_ticket_id"
    t.index ["user_id"], name: "index_case_work_logs_on_user_id"
  end

  create_table "case_work_order_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_ticket_id", null: false
    t.string "description", null: false
    t.decimal "quantity", precision: 10, scale: 2, default: "1.0", null: false
    t.string "unit"
    t.decimal "unit_cost", precision: 14, scale: 2
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "catalog_item_id"
    t.index ["case_ticket_id"], name: "index_case_work_order_items_on_case_ticket_id"
    t.index ["catalog_item_id"], name: "index_case_work_order_items_on_catalog_item_id"
  end

  create_table "catalog_categories", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "parent_id"
    t.string "name", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_catalog_categories_on_account_id"
    t.index ["parent_id"], name: "index_catalog_categories_on_parent_id"
  end

  create_table "catalog_item_components", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "kit_id", null: false
    t.bigint "component_id", null: false
    t.decimal "quantity", precision: 18, scale: 5, default: "1.0", null: false
    t.boolean "replaceable", default: false, null: false
    t.boolean "units_editable", default: false, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_catalog_item_components_on_account_id"
    t.index ["component_id"], name: "index_catalog_item_components_on_component_id"
    t.index ["kit_id", "component_id"], name: "index_catalog_item_components_on_kit_id_and_component_id", unique: true
    t.index ["kit_id"], name: "index_catalog_item_components_on_kit_id"
  end

  create_table "catalog_item_prices", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "catalog_item_id", null: false
    t.bigint "price_list_id", null: false
    t.decimal "price", precision: 14, scale: 2, default: "0.0", null: false
    t.string "currency", limit: 3
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "currency_id"
    t.index ["account_id"], name: "index_catalog_item_prices_on_account_id"
    t.index ["catalog_item_id", "price_list_id"], name: "index_catalog_item_prices_on_catalog_item_id_and_price_list_id", unique: true
    t.index ["catalog_item_id"], name: "index_catalog_item_prices_on_catalog_item_id"
    t.index ["currency_id"], name: "index_catalog_item_prices_on_currency_id"
    t.index ["price_list_id"], name: "index_catalog_item_prices_on_price_list_id"
  end

  create_table "catalog_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "sku"
    t.integer "kind", default: 0, null: false
    t.string "category"
    t.string "unit"
    t.decimal "price", precision: 14, scale: 2, default: "0.0", null: false
    t.string "currency", limit: 3, default: "MXN", null: false
    t.decimal "cost", precision: 14, scale: 2
    t.text "description"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "catalog_category_id"
    t.bigint "catalog_unit_id"
    t.bigint "tax_rate_id"
    t.boolean "price_includes_tax", default: false, null: false
    t.string "sat_code"
    t.bigint "withholding_rate_ids", default: [], null: false, array: true
    t.integer "duration_minutes"
    t.string "status", limit: 1, default: "A", null: false
    t.date "suspended_on"
    t.string "suspension_reason", limit: 250
    t.integer "catalog_status", default: 1, null: false
    t.datetime "cataloged_at"
    t.boolean "is_stockable", default: true, null: false
    t.boolean "is_kit", default: false, null: false
    t.string "purchase_unit", limit: 20
    t.decimal "purchase_unit_content", precision: 18, scale: 5, default: "1.0", null: false
    t.decimal "unit_weight", precision: 18, scale: 5, default: "0.0", null: false
    t.text "notes"
    t.bigint "extra_tax_rate_ids", default: [], null: false, array: true
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.bigint "currency_id"
    t.boolean "variable_price", default: false, null: false
    t.string "erp_id"
    t.datetime "erp_synced_at"
    t.boolean "uses_characteristics", default: false, null: false
    t.bigint "characteristic1_id"
    t.bigint "characteristic2_id"
    t.bigint "characteristic3_id"
    t.index "account_id, lower((name)::text)", name: "index_catalog_items_unique_name", unique: true
    t.index ["account_id", "active", "kind"], name: "index_catalog_items_on_account_id_and_active_and_kind"
    t.index ["account_id", "catalog_status"], name: "index_catalog_items_on_account_id_and_catalog_status"
    t.index ["account_id", "erp_id"], name: "index_catalog_items_on_erp_id", unique: true, where: "(erp_id IS NOT NULL)"
    t.index ["account_id", "sku"], name: "index_catalog_items_on_account_id_and_sku", unique: true, where: "(sku IS NOT NULL)"
    t.index ["account_id"], name: "index_catalog_items_on_account_id"
    t.index ["catalog_category_id"], name: "index_catalog_items_on_catalog_category_id"
    t.index ["catalog_unit_id"], name: "index_catalog_items_on_catalog_unit_id"
    t.index ["characteristic1_id"], name: "index_catalog_items_on_characteristic1_id"
    t.index ["characteristic2_id"], name: "index_catalog_items_on_characteristic2_id"
    t.index ["characteristic3_id"], name: "index_catalog_items_on_characteristic3_id"
    t.index ["currency_id"], name: "index_catalog_items_on_currency_id"
    t.index ["tax_rate_id"], name: "index_catalog_items_on_tax_rate_id"
  end

  create_table "catalog_units", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "abbreviation", null: false
    t.string "sat_code"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_catalog_units_on_account_id"
  end

  create_table "categories", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "portal_id", null: false
    t.string "name"
    t.text "description"
    t.integer "position"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "locale", default: "en"
    t.string "slug", null: false
    t.bigint "parent_category_id"
    t.bigint "associated_category_id"
    t.string "icon", default: ""
    t.index ["associated_category_id"], name: "index_categories_on_associated_category_id"
    t.index ["locale", "account_id"], name: "index_categories_on_locale_and_account_id"
    t.index ["locale"], name: "index_categories_on_locale"
    t.index ["parent_category_id"], name: "index_categories_on_parent_category_id"
    t.index ["slug", "locale", "portal_id"], name: "index_categories_on_slug_and_locale_and_portal_id", unique: true
  end

  create_table "channel_api", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "webhook_url"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "identifier"
    t.string "hmac_token"
    t.boolean "hmac_mandatory", default: false
    t.jsonb "additional_attributes", default: {}
    t.index ["hmac_token"], name: "index_channel_api_on_hmac_token", unique: true
    t.index ["identifier"], name: "index_channel_api_on_identifier", unique: true
  end

  create_table "channel_email", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "email", null: false
    t.string "forward_to_email", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "imap_enabled", default: false
    t.string "imap_address", default: ""
    t.integer "imap_port", default: 0
    t.string "imap_login", default: ""
    t.string "imap_password", default: ""
    t.boolean "imap_enable_ssl", default: true
    t.boolean "smtp_enabled", default: false
    t.string "smtp_address", default: ""
    t.integer "smtp_port", default: 0
    t.string "smtp_login", default: ""
    t.string "smtp_password", default: ""
    t.string "smtp_domain", default: ""
    t.boolean "smtp_enable_starttls_auto", default: true
    t.string "smtp_authentication", default: "login"
    t.string "smtp_openssl_verify_mode", default: "none"
    t.boolean "smtp_enable_ssl_tls", default: false
    t.jsonb "provider_config", default: {}
    t.string "provider"
    t.index ["email"], name: "index_channel_email_on_email", unique: true
    t.index ["forward_to_email"], name: "index_channel_email_on_forward_to_email", unique: true
  end

  create_table "channel_facebook_pages", id: :serial, force: :cascade do |t|
    t.string "page_id", null: false
    t.string "user_access_token", null: false
    t.string "page_access_token", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "instagram_id"
    t.index ["page_id", "account_id"], name: "index_channel_facebook_pages_on_page_id_and_account_id", unique: true
    t.index ["page_id"], name: "index_channel_facebook_pages_on_page_id"
  end

  create_table "channel_instagram", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "access_token", null: false
    t.string "instagram_id", null: false
    t.datetime "expires_at"
    t.jsonb "provider_config", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "instagram_id"], name: "index_channel_instagram_on_account_id_and_instagram_id", unique: true
    t.index ["instagram_id"], name: "index_channel_instagram_on_instagram_id", unique: true
  end

  create_table "channel_internal", force: :cascade do |t|
    t.integer "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_channel_internal_on_account_id", unique: true
  end

  create_table "channel_line", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "line_channel_id", null: false
    t.string "line_channel_secret", null: false
    t.string "line_channel_token", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["line_channel_id"], name: "index_channel_line_on_line_channel_id", unique: true
  end

  create_table "channel_sms", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "phone_number", null: false
    t.string "provider", default: "default"
    t.jsonb "provider_config", default: {}
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["phone_number"], name: "index_channel_sms_on_phone_number", unique: true
  end

  create_table "channel_telegram", force: :cascade do |t|
    t.string "bot_name"
    t.integer "account_id", null: false
    t.string "bot_token", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["bot_token"], name: "index_channel_telegram_on_bot_token", unique: true
  end

  create_table "channel_tests", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "user_id", null: false
    t.string "code", null: false
    t.string "mode", null: false
    t.string "status", default: "ready", null: false
    t.string "send_status", default: "pending", null: false
    t.string "receive_status", default: "pending", null: false
    t.text "send_error"
    t.bigint "conversation_id"
    t.bigint "outbound_message_id"
    t.bigint "inbound_message_id"
    t.datetime "started_at"
    t.datetime "sent_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_channel_tests_on_account_id"
    t.index ["inbox_id"], name: "index_channel_tests_on_inbox_id"
    t.index ["outbound_message_id"], name: "index_channel_tests_on_outbound_message_id"
    t.index ["user_id"], name: "index_channel_tests_on_user_id"
  end

  create_table "channel_tiktok", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "business_id", null: false
    t.string "access_token", null: false
    t.datetime "expires_at", null: false
    t.string "refresh_token", null: false
    t.datetime "refresh_token_expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "provider_name"
    t.index ["account_id", "business_id"], name: "index_channel_tiktok_on_account_id_and_business_id", unique: true
    t.index ["business_id"], name: "index_channel_tiktok_on_business_id", unique: true
  end

  create_table "channel_twilio_sms", force: :cascade do |t|
    t.string "phone_number"
    t.string "auth_token", null: false
    t.string "account_sid", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "medium", default: 0
    t.string "messaging_service_sid"
    t.string "api_key_sid"
    t.index ["account_sid", "phone_number"], name: "index_channel_twilio_sms_on_account_sid_and_phone_number", unique: true
    t.index ["messaging_service_sid"], name: "index_channel_twilio_sms_on_messaging_service_sid", unique: true
    t.index ["phone_number"], name: "index_channel_twilio_sms_on_phone_number", unique: true
  end

  create_table "channel_twitter_profiles", force: :cascade do |t|
    t.string "profile_id", null: false
    t.string "twitter_access_token", null: false
    t.string "twitter_access_token_secret", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "tweets_enabled", default: true
    t.index ["account_id", "profile_id"], name: "index_channel_twitter_profiles_on_account_id_and_profile_id", unique: true
  end

  create_table "channel_web_widgets", id: :serial, force: :cascade do |t|
    t.string "website_url"
    t.integer "account_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "website_token"
    t.string "widget_color", default: "#1f93ff"
    t.string "welcome_title"
    t.string "welcome_tagline"
    t.integer "feature_flags", default: 7, null: false
    t.integer "reply_time", default: 0
    t.string "hmac_token"
    t.boolean "pre_chat_form_enabled", default: false
    t.jsonb "pre_chat_form_options", default: {}
    t.boolean "hmac_mandatory", default: false
    t.boolean "continuity_via_email", default: true, null: false
    t.index ["hmac_token"], name: "index_channel_web_widgets_on_hmac_token", unique: true
    t.index ["website_token"], name: "index_channel_web_widgets_on_website_token", unique: true
  end

  create_table "channel_whatsapp", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "phone_number", null: false
    t.string "provider", default: "default"
    t.jsonb "provider_config", default: {}
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.jsonb "message_templates", default: {}
    t.datetime "message_templates_last_updated", precision: nil
    t.index ["phone_number"], name: "index_channel_whatsapp_on_phone_number", unique: true
  end

  create_table "client_deadlines", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "organization_id", null: false
    t.bigint "user_id"
    t.string "kind", default: "efirma", null: false
    t.string "label"
    t.date "expires_on", null: false
    t.string "rfc"
    t.string "serial"
    t.integer "notified_days"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "expires_on"], name: "index_client_deadlines_on_account_id_and_expires_on"
    t.index ["organization_id"], name: "index_client_deadlines_on_organization_id"
  end

  create_table "client_files", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "organization_id"
    t.bigint "contact_id"
    t.bigint "case_ticket_id"
    t.bigint "conversation_id"
    t.bigint "storage_attachment_id"
    t.bigint "blob_id"
    t.bigint "category_id"
    t.bigint "user_id"
    t.bigint "sender_contact_id"
    t.string "source", null: false
    t.string "direction", default: "team", null: false
    t.string "name", null: false
    t.string "storage", default: "local", null: false
    t.string "external_url", limit: 2048
    t.string "external_id"
    t.string "mime_type"
    t.bigint "byte_size"
    t.string "checksum"
    t.boolean "visible_to_client", default: false, null: false
    t.datetime "hidden_at"
    t.datetime "occurred_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "case_ticket_id"], name: "index_client_files_on_account_id_and_case_ticket_id"
    t.index ["account_id", "checksum"], name: "index_client_files_on_account_id_and_checksum"
    t.index ["account_id", "contact_id"], name: "index_client_files_on_account_id_and_contact_id"
    t.index ["account_id", "conversation_id"], name: "index_client_files_on_account_id_and_conversation_id"
    t.index ["account_id", "organization_id"], name: "index_client_files_on_account_id_and_organization_id"
    t.index ["storage_attachment_id"], name: "index_client_files_on_storage_attachment_id", unique: true
  end

  create_table "client_obligations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "obligation_assignment_id", null: false
    t.bigint "obligation_type_id", null: false
    t.string "period", null: false
    t.date "due_on", null: false
    t.string "status", default: "pending", null: false
    t.datetime "done_at"
    t.bigint "done_by_id"
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "reminder_task_id"
    t.index ["account_id", "period"], name: "index_client_obligations_on_account_id_and_period"
    t.index ["account_id"], name: "index_client_obligations_on_account_id"
    t.index ["obligation_assignment_id", "period"], name: "index_client_obligations_on_obligation_assignment_id_and_period", unique: true
    t.index ["obligation_assignment_id"], name: "index_client_obligations_on_obligation_assignment_id"
    t.index ["obligation_type_id"], name: "index_client_obligations_on_obligation_type_id"
  end

  create_table "client_payments", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "organization_id"
    t.bigint "contact_id"
    t.bigint "user_id"
    t.string "concept", null: false
    t.decimal "amount", precision: 14, scale: 2
    t.string "currency", default: "MXN", null: false
    t.date "due_on", null: false
    t.string "status", default: "pending", null: false
    t.datetime "reported_at"
    t.datetime "confirmed_at"
    t.bigint "confirmed_by_id"
    t.date "reminded_on"
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status", "due_on"], name: "index_client_payments_on_account_id_and_status_and_due_on"
    t.index ["account_id"], name: "index_client_payments_on_account_id"
    t.index ["contact_id"], name: "index_client_payments_on_contact_id"
    t.index ["organization_id"], name: "index_client_payments_on_organization_id"
  end

  create_table "client_portal_links", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "organization_id"
    t.bigint "contact_id"
    t.string "token", null: false
    t.boolean "active", default: true, null: false
    t.datetime "last_used_at"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_client_portal_links_on_account_id"
    t.index ["contact_id"], name: "index_client_portal_links_on_contact_id"
    t.index ["organization_id"], name: "index_client_portal_links_on_organization_id"
    t.index ["token"], name: "index_client_portal_links_on_token", unique: true
  end

  create_table "command_sessions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "inbox_id", null: false
    t.string "command", null: false
    t.string "current_step", null: false
    t.jsonb "collected_data", default: {}
    t.string "status", default: "active", null: false
    t.text "last_error"
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_command_sessions_on_account_id"
    t.index ["contact_id"], name: "index_command_sessions_on_contact_id"
    t.index ["conversation_id", "status"], name: "index_command_sessions_on_conversation_and_status"
    t.index ["conversation_id"], name: "index_command_sessions_on_conversation_id"
    t.index ["conversation_id"], name: "index_unique_active_session_per_conversation", unique: true, where: "((status)::text = 'active'::text)"
    t.index ["inbox_id"], name: "index_command_sessions_on_inbox_id"
    t.index ["status", "expires_at"], name: "index_command_sessions_on_status_and_expires_at"
    t.index ["user_id"], name: "index_command_sessions_on_user_id"
  end

  create_table "contact_inboxes", force: :cascade do |t|
    t.bigint "contact_id"
    t.bigint "inbox_id"
    t.string "source_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "hmac_verified", default: false
    t.string "pubsub_token"
    t.index ["contact_id"], name: "index_contact_inboxes_on_contact_id"
    t.index ["inbox_id", "source_id"], name: "index_contact_inboxes_on_inbox_id_and_source_id", unique: true
    t.index ["inbox_id"], name: "index_contact_inboxes_on_inbox_id"
    t.index ["pubsub_token"], name: "index_contact_inboxes_on_pubsub_token", unique: true
    t.index ["source_id"], name: "index_contact_inboxes_on_source_id"
  end

  create_table "contact_organizations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "organization_id", null: false
    t.string "role"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_contact_organizations_on_account_id"
    t.index ["contact_id", "organization_id"], name: "index_contact_organizations_on_contact_id_and_organization_id", unique: true
    t.index ["contact_id"], name: "index_contact_organizations_on_contact_id"
    t.index ["organization_id"], name: "index_contact_organizations_on_organization_id"
  end

  create_table "contact_trackings", force: :cascade do |t|
    t.bigint "contact_id", null: false
    t.bigint "conversation_id"
    t.bigint "inbox_id", null: false
    t.bigint "account_id", null: false
    t.string "objective", null: false
    t.datetime "scheduled_for", null: false
    t.integer "max_attempts", default: 3, null: false
    t.integer "attempt_count", default: 0, null: false
    t.integer "interval_days"
    t.text "ai_context"
    t.integer "quote_id"
    t.text "complementary_prompt"
    t.string "status", default: "pending", null: false
    t.datetime "last_attempt_at"
    t.text "last_message_sent"
    t.string "last_error"
    t.datetime "paused_at"
    t.json "whatsapp_templates", default: []
    t.integer "retry_interval_value", default: 30
    t.string "retry_interval_unit", default: "minutes"
    t.jsonb "last_sentiment_analysis", default: {}
    t.integer "response_adjustments_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "keyword_actions", default: [], null: false
    t.jsonb "calendar_integration_ids", default: [], null: false
    t.integer "tracking_template_id"
    t.integer "calendar_event_duration", default: 30
    t.datetime "appointment_at"
    t.string "last_intent"
    t.string "outcome"
    t.string "appointment_event_id"
    t.bigint "appointment_calendar_id"
    t.string "appointment_calendar_gid"
    t.bigint "tracking_campaign_id"
    t.jsonb "keyword_action_fired"
    t.string "appointment_status"
    t.datetime "interested_at"
    t.datetime "booked_at"
    t.boolean "paused_by_campaign", default: false, null: false
    t.datetime "dispatched_at"
    t.string "prospect_stage"
    t.string "prospect_exit"
    t.datetime "prospect_classified_at"
    t.datetime "handed_off_at"
    t.datetime "handoff_due_at"
    t.datetime "handoff_escalate_at"
    t.datetime "handoff_attended_at"
    t.datetime "handoff_reminded_at"
    t.datetime "handoff_escalated_at"
    t.string "subject_variant"
    t.integer "prospect_score"
    t.jsonb "prospect_score_parts", default: {}, null: false
    t.datetime "prospect_scored_at"
    t.jsonb "prospect_signals", default: [], null: false
    t.string "prospect_decision_maker"
    t.jsonb "motor2_state", default: {}, null: false
    t.bigint "contract_id"
    t.index "((last_sentiment_analysis ->> 'sentiment'::text))", name: "index_contact_trackings_on_sentiment"
    t.index ["account_id"], name: "index_contact_trackings_on_account_id"
    t.index ["appointment_at"], name: "index_contact_trackings_on_appointment_at"
    t.index ["contact_id", "inbox_id", "status"], name: "index_unique_active_tracking_per_contact_inbox", unique: true, where: "((status)::text = ANY ((ARRAY['pending'::character varying, 'scheduled'::character varying, 'active'::character varying, 'paused'::character varying])::text[]))"
    t.index ["contact_id"], name: "index_contact_trackings_on_contact_id"
    t.index ["contract_id"], name: "index_contact_trackings_on_contract_id"
    t.index ["conversation_id", "inbox_id"], name: "index_contact_trackings_on_conversation_id_and_inbox_id"
    t.index ["conversation_id"], name: "index_contact_trackings_on_conversation_id"
    t.index ["dispatched_at"], name: "index_contact_trackings_dispatched", where: "((status)::text = 'active'::text)"
    t.index ["handed_off_at"], name: "index_contact_trackings_on_pending_handoff", where: "((handed_off_at IS NOT NULL) AND (handoff_attended_at IS NULL))"
    t.index ["inbox_id"], name: "index_contact_trackings_on_inbox_id"
    t.index ["last_intent"], name: "index_contact_trackings_on_last_intent"
    t.index ["scheduled_for"], name: "index_contact_trackings_on_scheduled_for"
    t.index ["status", "scheduled_for"], name: "index_contact_trackings_on_status_and_scheduled_for"
    t.index ["status"], name: "index_contact_trackings_on_status"
    t.index ["tracking_campaign_id", "prospect_score"], name: "index_contact_trackings_on_campaign_and_score"
    t.index ["tracking_campaign_id", "prospect_stage"], name: "index_contact_trackings_on_campaign_and_prospect_stage"
    t.index ["tracking_campaign_id", "subject_variant"], name: "index_contact_trackings_on_campaign_and_subject_variant", where: "(subject_variant IS NOT NULL)"
    t.index ["tracking_campaign_id"], name: "index_contact_trackings_on_tracking_campaign_id"
    t.index ["tracking_template_id", "created_at"], name: "index_contact_trackings_on_tracking_template_id_and_created_at"
  end

  create_table "contacts", id: :serial, force: :cascade do |t|
    t.string "name", default: ""
    t.string "email"
    t.string "phone_number"
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.jsonb "additional_attributes", default: {}
    t.string "identifier"
    t.jsonb "custom_attributes", default: {}
    t.datetime "last_activity_at", precision: nil
    t.integer "contact_type", default: 0
    t.string "middle_name", default: ""
    t.string "last_name", default: ""
    t.string "location", default: ""
    t.string "country_code", default: ""
    t.boolean "blocked", default: false, null: false
    t.bigint "owner_id"
    t.datetime "opted_out_at"
    t.string "opted_out_source"
    t.datetime "email_bounced_at"
    t.string "email_bounce_reason"
    t.bigint "organization_id"
    t.bigint "prospect_list_id"
    t.boolean "list_quarantine", default: false, null: false
    t.string "driver_token"
    t.index "lower((email)::text), account_id", name: "index_contacts_on_lower_email_account_id"
    t.index ["account_id", "email", "phone_number", "identifier"], name: "index_contacts_on_nonempty_fields", where: "(((email)::text <> ''::text) OR ((phone_number)::text <> ''::text) OR ((identifier)::text <> ''::text))"
    t.index ["account_id", "last_activity_at"], name: "index_contacts_on_account_id_and_last_activity_at", order: { last_activity_at: "DESC NULLS LAST" }
    t.index ["account_id", "list_quarantine"], name: "index_contacts_on_list_quarantine", where: "list_quarantine"
    t.index ["account_id"], name: "index_contacts_on_account_id"
    t.index ["account_id"], name: "index_resolved_contact_account_id", where: "(((email)::text <> ''::text) OR ((phone_number)::text <> ''::text) OR ((identifier)::text <> ''::text))"
    t.index ["blocked"], name: "index_contacts_on_blocked"
    t.index ["driver_token"], name: "index_contacts_on_driver_token", unique: true, where: "(driver_token IS NOT NULL)"
    t.index ["email", "account_id"], name: "uniq_email_per_account_contact", unique: true
    t.index ["identifier", "account_id"], name: "uniq_identifier_per_account_contact", unique: true
    t.index ["name", "email", "phone_number", "identifier"], name: "index_contacts_on_name_email_phone_number_identifier", opclass: :gin_trgm_ops, using: :gin
    t.index ["organization_id"], name: "index_contacts_on_organization_id"
    t.index ["owner_id"], name: "index_contacts_on_owner_id"
    t.index ["phone_number", "account_id"], name: "index_contacts_on_phone_number_and_account_id"
    t.index ["prospect_list_id"], name: "index_contacts_on_prospect_list_id"
  end

  create_table "contract_types", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "color", default: "#2781F6", null: false
    t.integer "default_every", default: 1, null: false
    t.integer "default_unit", default: 2, null: false
    t.integer "default_term_months"
    t.boolean "default_auto_renew", default: true, null: false
    t.jsonb "custom_fields", default: [], null: false
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "automation", default: {}, null: false
    t.index ["account_id", "name"], name: "index_contract_types_on_account_id_and_name", unique: true
    t.index ["account_id"], name: "index_contract_types_on_account_id"
  end

  create_table "contracts", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_id"
    t.bigint "contract_type_id", null: false
    t.bigint "catalog_item_id"
    t.bigint "customer_asset_id"
    t.bigint "assignee_id"
    t.string "title", null: false
    t.decimal "quantity", precision: 12, scale: 2, default: "1.0", null: false
    t.decimal "price", precision: 14, scale: 2, default: "0.0", null: false
    t.string "currency", limit: 3, default: "MXN", null: false
    t.integer "every", default: 1, null: false
    t.integer "unit", default: 2, null: false
    t.date "starts_on", null: false
    t.date "next_charge_on"
    t.date "last_paid_on"
    t.integer "term_months"
    t.date "ends_on"
    t.boolean "auto_renew", default: true, null: false
    t.integer "status", default: 0, null: false
    t.date "cancelled_on"
    t.string "cancel_reason"
    t.jsonb "custom_attributes", default: {}, null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "price_from_catalog", default: false, null: false
    t.bigint "organization_id"
    t.jsonb "renewal", default: {}, null: false
    t.jsonb "included", default: {}, null: false
    t.index ["account_id", "ends_on"], name: "index_contracts_on_account_id_and_ends_on"
    t.index ["account_id", "status", "next_charge_on"], name: "index_contracts_on_account_id_and_status_and_next_charge_on"
    t.index ["account_id"], name: "index_contracts_on_account_id"
    t.index ["assignee_id"], name: "index_contracts_on_assignee_id"
    t.index ["catalog_item_id"], name: "index_contracts_on_catalog_item_id"
    t.index ["contact_id"], name: "index_contracts_on_contact_id"
    t.index ["contract_type_id"], name: "index_contracts_on_contract_type_id"
    t.index ["customer_asset_id"], name: "index_contracts_on_customer_asset_id"
    t.index ["organization_id"], name: "index_contracts_on_organization_id"
    t.check_constraint "contact_id IS NOT NULL OR organization_id IS NOT NULL", name: "contracts_contact_or_organization"
  end

  create_table "conversation_participants", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.bigint "conversation_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.datetime "last_read_at"
    t.index ["account_id"], name: "index_conversation_participants_on_account_id"
    t.index ["conversation_id"], name: "index_conversation_participants_on_conversation_id"
    t.index ["user_id", "conversation_id"], name: "index_conversation_participants_on_user_id_and_conversation_id", unique: true
    t.index ["user_id"], name: "index_conversation_participants_on_user_id"
  end

  create_table "conversations", id: :serial, force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "inbox_id", null: false
    t.integer "status", default: 0, null: false
    t.integer "assignee_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "contact_id"
    t.integer "display_id", null: false
    t.datetime "contact_last_seen_at", precision: nil
    t.datetime "agent_last_seen_at", precision: nil
    t.jsonb "additional_attributes", default: {}
    t.bigint "contact_inbox_id"
    t.uuid "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "identifier"
    t.datetime "last_activity_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.bigint "team_id"
    t.bigint "campaign_id"
    t.datetime "snoozed_until", precision: nil
    t.jsonb "custom_attributes", default: {}
    t.datetime "assignee_last_seen_at", precision: nil
    t.datetime "first_reply_created_at", precision: nil
    t.integer "priority"
    t.bigint "sla_policy_id"
    t.datetime "waiting_since"
    t.text "cached_label_list"
    t.bigint "kanban_type_process_id"
    t.bigint "kanban_process_id"
    t.datetime "kanban_moved_at"
    t.bigint "kanban_moved_by_id"
    t.string "kanban_move_source"
    t.string "kanban_move_reason"
    t.index ["account_id", "display_id"], name: "index_conversations_on_account_id_and_display_id", unique: true
    t.index ["account_id", "id"], name: "index_conversations_on_id_and_account_id"
    t.index ["account_id", "inbox_id", "status", "assignee_id"], name: "conv_acid_inbid_stat_asgnid_idx"
    t.index ["account_id"], name: "index_conversations_on_account_id"
    t.index ["assignee_id", "account_id"], name: "index_conversations_on_assignee_id_and_account_id"
    t.index ["campaign_id"], name: "index_conversations_on_campaign_id"
    t.index ["contact_id"], name: "index_conversations_on_contact_id"
    t.index ["contact_inbox_id"], name: "index_conversations_on_contact_inbox_id"
    t.index ["first_reply_created_at"], name: "index_conversations_on_first_reply_created_at"
    t.index ["inbox_id"], name: "index_conversations_on_inbox_id"
    t.index ["kanban_process_id"], name: "index_conversations_on_kanban_process_id"
    t.index ["kanban_type_process_id"], name: "index_conversations_on_kanban_type_process_id"
    t.index ["priority"], name: "index_conversations_on_priority"
    t.index ["status", "account_id"], name: "index_conversations_on_status_and_account_id"
    t.index ["status", "priority"], name: "index_conversations_on_status_and_priority"
    t.index ["team_id"], name: "index_conversations_on_team_id"
    t.index ["uuid"], name: "index_conversations_on_uuid", unique: true
    t.index ["waiting_since"], name: "index_conversations_on_waiting_since"
  end

  create_table "crm_article_components", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "article_id", null: false
    t.bigint "component_id", null: false
    t.decimal "quantity", precision: 18, scale: 5, default: "1.0", null: false
    t.boolean "replaceable", default: false, null: false
    t.boolean "units_editable", default: false, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_crm_article_components_on_account_id"
    t.index ["article_id", "component_id"], name: "index_crm_article_components_on_article_id_and_component_id", unique: true
    t.index ["article_id"], name: "index_crm_article_components_on_article_id"
    t.index ["component_id"], name: "index_crm_article_components_on_component_id"
  end

  create_table "crm_article_lines", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 50, null: false
    t.string "key", limit: 20
    t.bigint "group_id"
    t.boolean "is_default", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, lower((name)::text)", name: "index_crm_article_lines_unique_name", unique: true
    t.index ["account_id"], name: "index_crm_article_lines_on_account_id"
    t.index ["group_id"], name: "index_crm_article_lines_on_group_id"
  end

  create_table "crm_article_prices", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "article_id", null: false
    t.bigint "price_list_id", null: false
    t.decimal "price", precision: 18, scale: 6, default: "0.0", null: false
    t.bigint "currency_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_crm_article_prices_on_account_id"
    t.index ["article_id", "price_list_id"], name: "index_crm_article_prices_on_article_id_and_price_list_id", unique: true
    t.index ["article_id"], name: "index_crm_article_prices_on_article_id"
    t.index ["currency_id"], name: "index_crm_article_prices_on_currency_id"
    t.index ["price_list_id"], name: "index_crm_article_prices_on_price_list_id"
  end

  create_table "crm_article_taxes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "article_id", null: false
    t.bigint "tax_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_crm_article_taxes_on_account_id"
    t.index ["article_id", "tax_id"], name: "index_crm_article_taxes_on_article_id_and_tax_id", unique: true
    t.index ["article_id"], name: "index_crm_article_taxes_on_article_id"
    t.index ["tax_id"], name: "index_crm_article_taxes_on_tax_id"
  end

  create_table "crm_articles", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "catalog_status", default: 2, null: false
    t.string "key", limit: 20
    t.string "name", limit: 200, null: false
    t.string "normalized_name", limit: 200, null: false
    t.bigint "line_id"
    t.bigint "unit_id"
    t.string "status", limit: 1, default: "A", null: false
    t.boolean "is_stockable", default: true, null: false
    t.string "purchase_unit", limit: 20
    t.decimal "purchase_unit_content", precision: 18, scale: 5, default: "1.0", null: false
    t.decimal "unit_weight", precision: 18, scale: 5, default: "0.0", null: false
    t.text "notes"
    t.datetime "cataloged_at"
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "is_kit", default: false, null: false
    t.date "suspended_on"
    t.string "suspension_reason", limit: 250
    t.boolean "uses_characteristics", default: false, null: false
    t.bigint "characteristic1_id"
    t.bigint "characteristic2_id"
    t.bigint "characteristic3_id"
    t.string "erp_id"
    t.datetime "erp_synced_at"
    t.index "account_id, lower((key)::text)", name: "index_crm_articles_unique_key", unique: true, where: "(key IS NOT NULL)"
    t.index ["account_id", "catalog_status"], name: "index_crm_articles_on_account_id_and_catalog_status"
    t.index ["account_id", "erp_id"], name: "index_crm_articles_on_erp_id", unique: true, where: "(erp_id IS NOT NULL)"
    t.index ["account_id", "normalized_name"], name: "index_crm_articles_unique_name", unique: true
    t.index ["account_id"], name: "index_crm_articles_on_account_id"
    t.index ["characteristic1_id"], name: "index_crm_articles_on_characteristic1_id"
    t.index ["characteristic2_id"], name: "index_crm_articles_on_characteristic2_id"
    t.index ["characteristic3_id"], name: "index_crm_articles_on_characteristic3_id"
    t.index ["created_by_id"], name: "index_crm_articles_on_created_by_id"
    t.index ["line_id"], name: "index_crm_articles_on_line_id"
    t.index ["unit_id"], name: "index_crm_articles_on_unit_id"
    t.index ["updated_by_id"], name: "index_crm_articles_on_updated_by_id"
  end

  create_table "crm_characteristic_values", force: :cascade do |t|
    t.bigint "characteristic_id", null: false
    t.string "name", limit: 20, null: false
    t.string "code", limit: 3
    t.integer "position", default: 0, null: false
    t.string "erp_id"
    t.datetime "erp_synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "characteristic_id, lower((code)::text)", name: "index_crm_characteristic_values_unique_code", unique: true, where: "(code IS NOT NULL)"
    t.index "characteristic_id, lower((name)::text)", name: "index_crm_characteristic_values_unique_name", unique: true
    t.index ["characteristic_id", "erp_id"], name: "index_crm_characteristic_values_on_erp_id", unique: true, where: "(erp_id IS NOT NULL)"
  end

  create_table "crm_characteristics", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 60, null: false
    t.string "erp_id"
    t.datetime "erp_synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, lower((name)::text)", name: "index_crm_characteristics_unique_name", unique: true
    t.index ["account_id", "erp_id"], name: "index_crm_characteristics_on_erp_id", unique: true, where: "(erp_id IS NOT NULL)"
  end

  create_table "crm_cities", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "state_id", null: false
    t.string "name", limit: 50, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "is_default", default: false, null: false
    t.index "state_id, lower((name)::text)", name: "index_crm_cities_unique_name", unique: true
    t.index ["account_id"], name: "index_crm_cities_on_account_id"
    t.index ["state_id"], name: "index_crm_cities_on_state_id"
  end

  create_table "crm_countries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 50, null: false
    t.string "abbreviation", limit: 10
    t.string "iso_code", limit: 3
    t.boolean "is_default", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, lower((name)::text)", name: "index_crm_countries_unique_name", unique: true
    t.index ["account_id"], name: "index_crm_countries_on_account_id"
  end

  create_table "crm_currencies", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 50, null: false
    t.string "iso_code", limit: 3
    t.string "symbol", limit: 10
    t.string "amount_in_words", limit: 50
    t.boolean "is_local", default: false, null: false
    t.decimal "fixed_exchange_rate", precision: 14, scale: 6
    t.boolean "is_default", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "erp_id"
    t.datetime "erp_synced_at"
    t.index "account_id, lower((name)::text)", name: "index_crm_currencies_unique_name", unique: true
    t.index ["account_id", "erp_id"], name: "index_crm_currencies_on_erp_id", unique: true, where: "(erp_id IS NOT NULL)"
    t.index ["account_id"], name: "index_crm_currencies_on_account_id"
  end

  create_table "crm_lookups", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "kind", null: false
    t.string "name", limit: 100, null: false
    t.boolean "is_default", default: false, null: false
    t.integer "position", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "erp_id"
    t.datetime "erp_synced_at"
    t.boolean "for_distributors", default: false, null: false
    t.index "account_id, kind, lower((name)::text)", name: "index_crm_lookups_unique_name", unique: true
    t.index ["account_id", "kind", "erp_id"], name: "index_crm_lookups_on_erp_id", unique: true, where: "(erp_id IS NOT NULL)"
    t.index ["account_id"], name: "index_crm_lookups_on_account_id"
  end

  create_table "crm_organization_addresses", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "organization_id", null: false
    t.string "consignee_name", limit: 100, null: false
    t.string "street", limit: 100
    t.string "exterior_number", limit: 10
    t.string "interior_number", limit: 10
    t.string "neighborhood", limit: 100
    t.string "town", limit: 100
    t.string "reference", limit: 100
    t.bigint "city_id"
    t.string "postal_code", limit: 10
    t.string "tax_id", limit: 18
    t.string "phone", limit: 35
    t.string "phone2", limit: 35
    t.string "email"
    t.string "contact_name", limit: 100
    t.boolean "is_primary", default: false, null: false
    t.boolean "for_billing", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "erp_id"
    t.datetime "erp_synced_at"
    t.index ["account_id", "erp_id"], name: "index_crm_organization_addresses_on_erp_id", unique: true, where: "(erp_id IS NOT NULL)"
    t.index ["account_id"], name: "index_crm_organization_addresses_on_account_id"
    t.index ["city_id"], name: "index_crm_organization_addresses_on_city_id"
    t.index ["organization_id"], name: "index_crm_organization_addresses_on_organization_id"
    t.index ["organization_id"], name: "index_crm_organization_addresses_one_billing", unique: true, where: "for_billing"
    t.index ["organization_id"], name: "index_crm_organization_addresses_one_primary", unique: true, where: "is_primary"
  end

  create_table "crm_organization_contacts", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "organization_id", null: false
    t.integer "contact_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_crm_organization_contacts_on_account_id"
    t.index ["contact_id"], name: "index_crm_organization_contacts_on_contact_id", unique: true
    t.index ["organization_id"], name: "index_crm_organization_contacts_on_organization_id"
  end

  create_table "crm_organizations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "organization_type", default: 2, null: false
    t.string "key", limit: 20
    t.string "legal_name", limit: 100, null: false
    t.string "trade_name", limit: 100, null: false
    t.string "phone", limit: 35
    t.string "email"
    t.string "tax_id", limit: 18
    t.bigint "customer_type_id"
    t.bigint "rating_id"
    t.bigint "industry_id"
    t.bigint "origin_id"
    t.bigint "zone_id"
    t.bigint "collector_id"
    t.bigint "seller_id"
    t.bigint "payment_term_id"
    t.bigint "currency_id"
    t.boolean "respect_seller", default: false, null: false
    t.decimal "credit_limit", precision: 14, scale: 2, default: "0.0", null: false
    t.string "status", limit: 1, default: "A", null: false
    t.date "suspended_on"
    t.string "suspension_reason", limit: 250
    t.boolean "charge_taxes", default: true, null: false
    t.boolean "withholds_taxes", default: false, null: false
    t.string "cfdi_use", limit: 4
    t.string "sat_payment_form", limit: 3
    t.string "invoice_email"
    t.text "notes"
    t.datetime "converted_at"
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "erp_id"
    t.datetime "erp_synced_at"
    t.index "account_id, lower((key)::text)", name: "index_crm_organizations_unique_key", unique: true, where: "(key IS NOT NULL)"
    t.index "account_id, lower((legal_name)::text)", name: "index_crm_organizations_unique_legal_name", unique: true
    t.index "account_id, lower((trade_name)::text)", name: "index_crm_organizations_unique_trade_name", unique: true
    t.index ["account_id", "erp_id"], name: "index_crm_organizations_on_erp_id", unique: true, where: "(erp_id IS NOT NULL)"
    t.index ["account_id", "organization_type"], name: "index_crm_organizations_on_account_id_and_organization_type"
    t.index ["account_id"], name: "index_crm_organizations_on_account_id"
    t.index ["collector_id"], name: "index_crm_organizations_on_collector_id"
    t.index ["created_by_id"], name: "index_crm_organizations_on_created_by_id"
    t.index ["currency_id"], name: "index_crm_organizations_on_currency_id"
    t.index ["customer_type_id"], name: "index_crm_organizations_on_customer_type_id"
    t.index ["industry_id"], name: "index_crm_organizations_on_industry_id"
    t.index ["origin_id"], name: "index_crm_organizations_on_origin_id"
    t.index ["payment_term_id"], name: "index_crm_organizations_on_payment_term_id"
    t.index ["rating_id"], name: "index_crm_organizations_on_rating_id"
    t.index ["seller_id"], name: "index_crm_organizations_on_seller_id"
    t.index ["updated_by_id"], name: "index_crm_organizations_on_updated_by_id"
    t.index ["zone_id"], name: "index_crm_organizations_on_zone_id"
  end

  create_table "crm_payment_term_installments", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "payment_term_id", null: false
    t.integer "days", default: 0, null: false
    t.decimal "percent", precision: 5, scale: 2, default: "100.0", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_crm_payment_term_installments_on_account_id"
    t.index ["payment_term_id"], name: "index_crm_payment_term_installments_on_payment_term_id"
  end

  create_table "crm_payment_terms", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 100, null: false
    t.decimal "early_payment_discount_percent", precision: 5, scale: 2, default: "0.0", null: false
    t.integer "early_payment_days", default: 0, null: false
    t.boolean "is_default", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, lower((name)::text)", name: "index_crm_payment_terms_unique_name", unique: true
    t.index ["account_id"], name: "index_crm_payment_terms_on_account_id"
  end

  create_table "crm_quote_item_taxes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "item_id", null: false
    t.bigint "tax_id"
    t.string "name", limit: 30, null: false
    t.integer "tax_type", null: false
    t.decimal "percent", precision: 9, scale: 6, default: "0.0", null: false
    t.decimal "base_amount", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "amount", precision: 18, scale: 6, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "gross_base_amount", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "gross_amount", precision: 18, scale: 6, default: "0.0", null: false
    t.index ["account_id"], name: "index_crm_quote_item_taxes_on_account_id"
    t.index ["item_id", "tax_id"], name: "index_crm_quote_item_taxes_on_item_id_and_tax_id", unique: true
    t.index ["item_id"], name: "index_crm_quote_item_taxes_on_item_id"
    t.index ["tax_id"], name: "index_crm_quote_item_taxes_on_tax_id"
  end

  create_table "crm_quote_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "quote_id", null: false
    t.bigint "parent_item_id"
    t.integer "position", default: 0, null: false
    t.string "role", limit: 1, default: "N", null: false
    t.bigint "article_id"
    t.string "key", limit: 20
    t.string "description", limit: 200, null: false
    t.string "unit", limit: 20
    t.bigint "price_list_id"
    t.decimal "quantity", precision: 18, scale: 5, default: "1.0", null: false
    t.decimal "unit_price", precision: 18, scale: 6, default: "0.0", null: false
    t.decimal "discount_percent", precision: 9, scale: 6, default: "0.0", null: false
    t.decimal "gross_amount", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "discount_amount", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "net_amount", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "tax_amount", precision: 18, scale: 6, default: "0.0", null: false
    t.decimal "withholding_amount", precision: 18, scale: 6, default: "0.0", null: false
    t.text "notes"
    t.text "extra_notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "warehouse_id"
    t.index ["account_id"], name: "index_crm_quote_items_on_account_id"
    t.index ["article_id"], name: "index_crm_quote_items_on_article_id"
    t.index ["parent_item_id"], name: "index_crm_quote_items_on_parent_item_id"
    t.index ["price_list_id"], name: "index_crm_quote_items_on_price_list_id"
    t.index ["quote_id"], name: "index_crm_quote_items_on_quote_id"
    t.index ["warehouse_id"], name: "index_crm_quote_items_on_warehouse_id"
  end

  create_table "crm_quote_series", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.string "series", limit: 8, null: false
    t.integer "last_number", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, upper((series)::text)", name: "index_crm_quote_series_unique_series", unique: true
    t.index ["account_id", "user_id"], name: "index_crm_quote_series_on_account_id_and_user_id", unique: true
    t.index ["account_id"], name: "index_crm_quote_series_on_account_id"
    t.index ["user_id"], name: "index_crm_quote_series_on_user_id"
  end

  create_table "crm_quote_taxes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "quote_id", null: false
    t.bigint "tax_id"
    t.string "name", limit: 30, null: false
    t.integer "tax_type", null: false
    t.decimal "percent", precision: 9, scale: 6, default: "0.0", null: false
    t.decimal "base_amount", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "gross_base_amount", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "amount", precision: 18, scale: 6, default: "0.0", null: false
    t.decimal "gross_amount", precision: 18, scale: 6, default: "0.0", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_crm_quote_taxes_on_account_id"
    t.index ["quote_id", "tax_id"], name: "index_crm_quote_taxes_on_quote_id_and_tax_id", unique: true
    t.index ["quote_id"], name: "index_crm_quote_taxes_on_quote_id"
    t.index ["tax_id"], name: "index_crm_quote_taxes_on_tax_id"
  end

  create_table "crm_quotes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "series", limit: 8, null: false
    t.integer "number", null: false
    t.string "folio", limit: 20, null: false
    t.string "status", limit: 1, default: "N", null: false
    t.bigint "organization_id", null: false
    t.integer "contact_id"
    t.bigint "shipping_address_id"
    t.bigint "seller_id"
    t.bigint "currency_id"
    t.bigint "payment_term_id"
    t.decimal "exchange_rate", precision: 18, scale: 6, default: "1.0", null: false
    t.date "quote_date", null: false
    t.date "valid_until"
    t.date "delivery_date"
    t.string "cfdi_use", limit: 4
    t.string "sat_payment_method", limit: 3
    t.string "purchase_order", limit: 35
    t.date "purchase_order_date"
    t.text "header_notes"
    t.text "footer_notes"
    t.string "extra_discount_type", limit: 1, default: "P", null: false
    t.decimal "extra_discount_value", precision: 15, scale: 6, default: "0.0", null: false
    t.decimal "extra_discount_percent", precision: 9, scale: 6, default: "0.0", null: false
    t.decimal "extra_discount_amount", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "freight", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "other_charges", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "subtotal", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "discount_total", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "net_amount", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "tax_total", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "withholding_total", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "total", precision: 15, scale: 2, default: "0.0", null: false
    t.datetime "status_changed_at"
    t.bigint "status_changed_by_id"
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "public_token", null: false
    t.bigint "warehouse_id", null: false
    t.index ["account_id", "folio"], name: "index_crm_quotes_on_account_id_and_folio", unique: true
    t.index ["account_id", "status", "quote_date"], name: "index_crm_quotes_on_account_id_and_status_and_quote_date"
    t.index ["account_id"], name: "index_crm_quotes_on_account_id"
    t.index ["contact_id"], name: "index_crm_quotes_on_contact_id"
    t.index ["created_by_id"], name: "index_crm_quotes_on_created_by_id"
    t.index ["currency_id"], name: "index_crm_quotes_on_currency_id"
    t.index ["organization_id"], name: "index_crm_quotes_on_organization_id"
    t.index ["payment_term_id"], name: "index_crm_quotes_on_payment_term_id"
    t.index ["public_token"], name: "index_crm_quotes_on_public_token", unique: true
    t.index ["seller_id"], name: "index_crm_quotes_on_seller_id"
    t.index ["shipping_address_id"], name: "index_crm_quotes_on_shipping_address_id"
    t.index ["status_changed_by_id"], name: "index_crm_quotes_on_status_changed_by_id"
    t.index ["updated_by_id"], name: "index_crm_quotes_on_updated_by_id"
    t.index ["warehouse_id"], name: "index_crm_quotes_on_warehouse_id"
  end

  create_table "crm_sellers", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 100, null: false
    t.text "notes"
    t.bigint "user_id"
    t.boolean "is_default", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "erp_id"
    t.datetime "erp_synced_at"
    t.index "account_id, lower((name)::text)", name: "index_crm_sellers_unique_name", unique: true
    t.index ["account_id", "erp_id"], name: "index_crm_sellers_on_erp_id", unique: true, where: "(erp_id IS NOT NULL)"
    t.index ["account_id", "user_id"], name: "index_crm_sellers_unique_user", unique: true, where: "(user_id IS NOT NULL)"
    t.index ["account_id"], name: "index_crm_sellers_on_account_id"
    t.index ["user_id"], name: "index_crm_sellers_on_user_id"
  end

  create_table "crm_settings", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.boolean "require_delivery_date", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "show_article_notes", default: true, null: false
    t.boolean "show_kit_components", default: false, null: false
    t.jsonb "erp_fingerprint"
    t.jsonb "erp_connection"
    t.index ["account_id"], name: "index_crm_settings_on_account_id", unique: true
  end

  create_table "crm_states", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "country_id", null: false
    t.string "name", limit: 50, null: false
    t.string "abbreviation", limit: 10
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "country_id, lower((name)::text)", name: "index_crm_states_unique_name", unique: true
    t.index ["account_id"], name: "index_crm_states_on_account_id"
    t.index ["country_id"], name: "index_crm_states_on_country_id"
  end

  create_table "crm_taxes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 30, null: false
    t.integer "tax_type", default: 1, null: false
    t.decimal "percent", precision: 9, scale: 6, default: "0.0", null: false
    t.boolean "is_default", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, lower((name)::text)", name: "index_crm_taxes_unique_name", unique: true
    t.index ["account_id"], name: "index_crm_taxes_on_account_id"
  end

  create_table "crm_units", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 20, null: false
    t.string "sat_key", limit: 3
    t.boolean "is_default", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, lower((name)::text)", name: "index_crm_units_unique_name", unique: true
    t.index ["account_id"], name: "index_crm_units_on_account_id"
  end

  create_table "crm_warehouses", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 50, null: false
    t.string "short_name", limit: 30, null: false
    t.boolean "is_default", default: false, null: false
    t.boolean "active", default: true, null: false
    t.string "erp_id"
    t.datetime "erp_synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, lower((name)::text)", name: "index_crm_warehouses_unique_name", unique: true
    t.index "account_id, lower((short_name)::text)", name: "index_crm_warehouses_unique_short_name", unique: true
    t.index ["account_id", "erp_id"], name: "index_crm_warehouses_on_erp_id", unique: true, where: "(erp_id IS NOT NULL)"
    t.index ["account_id"], name: "index_crm_warehouses_one_main", unique: true, where: "is_default"
  end

  create_table "csat_survey_responses", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "message_id", null: false
    t.integer "rating", null: false
    t.text "feedback_message"
    t.bigint "contact_id", null: false
    t.bigint "assigned_agent_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_csat_survey_responses_on_account_id"
    t.index ["assigned_agent_id"], name: "index_csat_survey_responses_on_assigned_agent_id"
    t.index ["contact_id"], name: "index_csat_survey_responses_on_contact_id"
    t.index ["conversation_id"], name: "index_csat_survey_responses_on_conversation_id"
    t.index ["message_id"], name: "index_csat_survey_responses_on_message_id", unique: true
  end

  create_table "custom_attribute_definitions", force: :cascade do |t|
    t.string "attribute_display_name"
    t.string "attribute_key"
    t.integer "attribute_display_type", default: 0
    t.integer "default_value"
    t.integer "attribute_model", default: 0
    t.bigint "account_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.text "attribute_description"
    t.jsonb "attribute_values", default: []
    t.string "regex_pattern"
    t.string "regex_cue"
    t.index ["account_id"], name: "index_custom_attribute_definitions_on_account_id"
    t.index ["attribute_key", "attribute_model", "account_id"], name: "attribute_key_model_index", unique: true
  end

  create_table "custom_filters", force: :cascade do |t|
    t.string "name", null: false
    t.integer "filter_type", default: 0, null: false
    t.jsonb "query", default: "{}", null: false
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "shared", default: false, null: false
    t.index ["account_id", "filter_type", "shared"], name: "index_custom_filters_on_account_type_shared"
    t.index ["account_id"], name: "index_custom_filters_on_account_id"
    t.index ["user_id"], name: "index_custom_filters_on_user_id"
  end

  create_table "custom_roles", force: :cascade do |t|
    t.string "name"
    t.string "description"
    t.bigint "account_id", null: false
    t.text "permissions", default: [], array: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_custom_roles_on_account_id"
  end

  create_table "customer_assets", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_id"
    t.string "name", null: false
    t.string "brand"
    t.string "model"
    t.string "serial"
    t.string "location"
    t.date "installed_on"
    t.date "warranty_until"
    t.text "notes"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "organization_id"
    t.bigint "equipment_type_id"
    t.string "identifier"
    t.string "identifier_key"
    t.jsonb "fields", default: {}, null: false
    t.decimal "meter_value", precision: 12, scale: 1
    t.datetime "meter_read_at"
    t.bigint "default_driver_id"
    t.boolean "delivery_vehicle", default: false, null: false
    t.index ["account_id", "identifier_key"], name: "index_customer_assets_on_account_identifier", unique: true, where: "(identifier_key IS NOT NULL)"
    t.index ["account_id"], name: "index_customer_assets_on_account_id"
    t.index ["contact_id"], name: "index_customer_assets_on_contact_id"
    t.index ["equipment_type_id"], name: "index_customer_assets_on_equipment_type_id"
    t.index ["organization_id"], name: "index_customer_assets_on_organization_id"
    t.check_constraint "contact_id IS NOT NULL OR organization_id IS NOT NULL", name: "customer_assets_contact_or_organization"
  end

  create_table "dashboard_apps", force: :cascade do |t|
    t.string "title", null: false
    t.jsonb "content", default: []
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_dashboard_apps_on_account_id"
    t.index ["user_id"], name: "index_dashboard_apps_on_user_id"
  end

  create_table "data_imports", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "data_type", null: false
    t.integer "status", default: 0, null: false
    t.text "processing_errors"
    t.integer "total_records"
    t.integer "processed_records"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "updated_records"
    t.integer "duplicated_records"
    t.index ["account_id"], name: "index_data_imports_on_account_id"
  end

  create_table "delivery_runs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.date "run_on", null: false
    t.bigint "customer_asset_id"
    t.bigint "driver_id"
    t.string "status", default: "open", null: false
    t.string "token", null: false
    t.datetime "sent_at"
    t.decimal "cash_counted", precision: 14, scale: 2
    t.datetime "settled_at"
    t.bigint "settled_by_id"
    t.bigint "created_by_id"
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "last_report_at"
    t.index ["account_id", "run_on"], name: "index_delivery_runs_on_account_id_and_run_on"
    t.index ["account_id"], name: "index_delivery_runs_on_account_id"
    t.index ["token"], name: "index_delivery_runs_on_token", unique: true
  end

  create_table "delivery_stops", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "delivery_run_id", null: false
    t.bigint "quote_id", null: false
    t.integer "position", default: 0, null: false
    t.string "status", default: "pending", null: false
    t.string "received_by"
    t.text "signature"
    t.string "note"
    t.decimal "collected", precision: 14, scale: 2, default: "0.0", null: false
    t.string "payment_method"
    t.datetime "delivered_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_delivery_stops_on_account_id"
    t.index ["delivery_run_id"], name: "index_delivery_stops_on_delivery_run_id"
    t.index ["quote_id"], name: "index_delivery_stops_on_quote_id"
  end

  create_table "demo_imports", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.string "name", null: false
    t.string "source"
    t.jsonb "created_ids", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_demo_imports_on_account_id"
    t.index ["user_id"], name: "index_demo_imports_on_user_id"
  end

  create_table "document_requests", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "organization_id"
    t.bigint "contact_id"
    t.bigint "user_id"
    t.string "name", null: false
    t.text "description"
    t.string "frequency", default: "monthly", null: false
    t.integer "day", default: 5, null: false
    t.string "last_period"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_document_requests_on_account_id"
    t.index ["contact_id"], name: "index_document_requests_on_contact_id"
    t.index ["organization_id"], name: "index_document_requests_on_organization_id"
  end

  create_table "drive_connections", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.string "google_email", null: false
    t.jsonb "tokens", default: {}, null: false
    t.jsonb "folders", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_drive_connections_on_account_id", unique: true
  end

  create_table "email_signatures", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "created_by_id"
    t.string "name", null: false
    t.boolean "principal", default: false, null: false
    t.string "layout", default: "left", null: false
    t.string "color", default: "#1f5fbf", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, lower((name)::text)", name: "index_email_signatures_on_account_and_name", unique: true
    t.index ["account_id"], name: "index_email_signatures_on_account_id"
  end

  create_table "email_suppressions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "email", null: false
    t.string "reason", null: false
    t.datetime "created_at", null: false
    t.index ["account_id", "email"], name: "index_email_suppressions_on_account_id_and_email", unique: true
    t.index ["account_id"], name: "index_email_suppressions_on_account_id"
  end

  create_table "email_templates", force: :cascade do |t|
    t.string "name", null: false
    t.text "body", null: false
    t.integer "account_id"
    t.integer "template_type", default: 1
    t.integer "locale", default: 0, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["name", "account_id"], name: "index_email_templates_on_name_and_account_id", unique: true
  end

  create_table "equipment_readings", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "customer_asset_id", null: false
    t.bigint "case_ticket_id"
    t.bigint "user_id"
    t.decimal "value", precision: 12, scale: 1, null: false
    t.datetime "read_at", null: false
    t.string "source", default: "manual", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_equipment_readings_on_account_id"
    t.index ["case_ticket_id"], name: "index_equipment_readings_on_case_ticket_id"
    t.index ["customer_asset_id", "read_at"], name: "index_equipment_readings_on_customer_asset_id_and_read_at"
    t.index ["customer_asset_id"], name: "index_equipment_readings_on_customer_asset_id"
    t.index ["user_id"], name: "index_equipment_readings_on_user_id"
  end

  create_table "equipment_receptions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_ticket_id", null: false
    t.bigint "customer_asset_id"
    t.bigint "user_id"
    t.decimal "meter_value", precision: 12, scale: 1
    t.jsonb "answers", default: {}, null: false
    t.text "reported_fault"
    t.datetime "promised_at"
    t.text "signature"
    t.string "signed_by"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_equipment_receptions_on_account_id"
    t.index ["case_ticket_id"], name: "index_equipment_receptions_on_case_ticket_id", unique: true
    t.index ["customer_asset_id"], name: "index_equipment_receptions_on_customer_asset_id"
    t.index ["user_id"], name: "index_equipment_receptions_on_user_id"
  end

  create_table "equipment_types", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "plural"
    t.string "identifier_label", default: "Serie", null: false
    t.string "meter_unit"
    t.string "technician_label", default: "Técnico", null: false
    t.jsonb "fields", default: [], null: false
    t.jsonb "intake_items", default: [], null: false
    t.string "preset"
    t.integer "position", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_equipment_types_on_account_id"
  end

  create_table "erp_collection_bots", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "external_db_connection_id", null: false
    t.bigint "external_db_query_id"
    t.bigint "inbox_id"
    t.string "name", null: false
    t.text "message_template"
    t.string "phone_column", default: "TELEFONO", null: false
    t.integer "run_hour", default: 8, null: false
    t.boolean "mode_b_enabled", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "last_run_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_erp_collection_bots_on_account_id"
  end

  create_table "event_attendees", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "event_id", null: false
    t.bigint "contact_id", null: false
    t.integer "status", default: 0, null: false
    t.string "source", default: "manual", null: false
    t.datetime "invited_at"
    t.datetime "confirmed_at"
    t.datetime "attended_at"
    t.datetime "cancelled_at"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status"], name: "index_event_attendees_on_account_id_and_status"
    t.index ["account_id"], name: "index_event_attendees_on_account_id"
    t.index ["contact_id"], name: "index_event_attendees_on_contact_id"
    t.index ["event_id", "contact_id"], name: "index_event_attendees_on_event_id_and_contact_id", unique: true
    t.index ["event_id"], name: "index_event_attendees_on_event_id"
    t.index ["updated_by_id"], name: "index_event_attendees_on_updated_by_id"
  end

  create_table "event_capture_links", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "event_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "user_id"
    t.string "code", null: false
    t.text "message", null: false
    t.integer "captures_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_event_capture_links_on_account_id"
    t.index ["code"], name: "index_event_capture_links_on_code", unique: true
    t.index ["event_id"], name: "index_event_capture_links_on_event_id"
    t.index ["inbox_id"], name: "index_event_capture_links_on_inbox_id"
    t.index ["user_id"], name: "index_event_capture_links_on_user_id"
  end

  create_table "events", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "kind", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.datetime "starts_at", null: false
    t.datetime "ends_at"
    t.string "location"
    t.string "meeting_url"
    t.integer "capacity"
    t.text "description"
    t.bigint "owner_id"
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "starts_at"], name: "index_events_on_account_id_and_starts_at"
    t.index ["account_id"], name: "index_events_on_account_id"
    t.index ["owner_id"], name: "index_events_on_owner_id"
  end

  create_table "external_db_connections", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "engine", default: 0, null: false
    t.string "host", null: false
    t.integer "port", null: false
    t.string "database", null: false
    t.string "username"
    t.string "password"
    t.jsonb "options", default: {}, null: false
    t.boolean "read_only", default: true, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "erp_type", default: 0, null: false
    t.string "company_suffix"
    t.index ["account_id", "name"], name: "index_external_db_connections_on_account_id_and_name", unique: true
  end

  create_table "external_db_queries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "external_db_connection_id", null: false
    t.string "name", null: false
    t.string "description"
    t.text "sql_template", null: false
    t.jsonb "params_schema", default: [], null: false
    t.integer "row_limit", default: 200, null: false
    t.boolean "ai_enabled", default: false, null: false
    t.integer "result_format", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_external_db_queries_on_account_id"
    t.index ["external_db_connection_id", "name"], name: "index_external_db_queries_on_connection_and_name", unique: true
  end

  create_table "folders", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "category_id", null: false
    t.string "name"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "general_conditions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "title", limit: 100, null: false
    t.text "body", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, lower((title)::text)", name: "index_general_conditions_on_account_and_title", unique: true
    t.index ["account_id"], name: "index_general_conditions_on_account_id"
  end

  create_table "google_sheet_rows", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "knowledge_source_id", null: false
    t.integer "row_index", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_google_sheet_rows_on_account_id"
    t.index ["knowledge_source_id", "row_index"], name: "idx_google_sheet_rows_unique", unique: true
  end

  create_table "inbox_members", id: :serial, force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "inbox_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["inbox_id", "user_id"], name: "index_inbox_members_on_inbox_id_and_user_id", unique: true
    t.index ["inbox_id"], name: "index_inbox_members_on_inbox_id"
  end

  create_table "inboxes", id: :serial, force: :cascade do |t|
    t.integer "channel_id", null: false
    t.integer "account_id", null: false
    t.string "name", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "channel_type"
    t.boolean "enable_auto_assignment", default: true
    t.boolean "greeting_enabled", default: false
    t.string "greeting_message"
    t.string "email_address"
    t.boolean "working_hours_enabled", default: false
    t.string "out_of_office_message"
    t.string "timezone", default: "UTC"
    t.boolean "enable_email_collect", default: true
    t.boolean "csat_survey_enabled", default: false
    t.boolean "allow_messages_after_resolved", default: true
    t.jsonb "auto_assignment_config", default: {}
    t.boolean "lock_to_single_conversation", default: false, null: false
    t.bigint "portal_id"
    t.integer "sender_name_type", default: 0, null: false
    t.string "business_name"
    t.boolean "allow_agent_to_delete_message", default: true, null: false
    t.string "external_token"
    t.boolean "csat_response_visible", default: false, null: false
    t.index ["account_id"], name: "index_inboxes_on_account_id"
    t.index ["channel_id", "channel_type"], name: "index_inboxes_on_channel_id_and_channel_type"
    t.index ["portal_id"], name: "index_inboxes_on_portal_id"
  end

  create_table "installation_configs", force: :cascade do |t|
    t.string "name", null: false
    t.jsonb "serialized_value", default: {}, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "locked", default: true, null: false
    t.index ["name", "created_at"], name: "index_installation_configs_on_name_and_created_at", unique: true
    t.index ["name"], name: "index_installation_configs_on_name", unique: true
  end

  create_table "integrations_hooks", force: :cascade do |t|
    t.integer "status", default: 1
    t.integer "inbox_id"
    t.integer "account_id"
    t.string "app_id"
    t.integer "hook_type", default: 0
    t.string "reference_id"
    t.string "access_token"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.jsonb "settings", default: {}
  end

  create_table "inventory_units", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "unit_type_id", null: false
    t.string "code"
    t.string "title", default: "", null: false
    t.string "custom_title"
    t.integer "status", default: 0, null: false
    t.decimal "price", precision: 14, scale: 2
    t.string "currency", default: "MXN", null: false
    t.jsonb "values", default: {}, null: false
    t.text "description"
    t.string "location"
    t.string "map_url"
    t.bigint "owner_contact_id"
    t.bigint "cover_photo_id"
    t.date "listed_on", null: false
    t.date "sold_on"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "code"], name: "index_inventory_units_on_account_id_and_code", unique: true, where: "((code IS NOT NULL) AND ((code)::text <> ''::text))"
    t.index ["account_id", "status"], name: "index_inventory_units_on_account_id_and_status"
    t.index ["owner_contact_id"], name: "index_inventory_units_on_owner_contact_id"
    t.index ["unit_type_id"], name: "index_inventory_units_on_unit_type_id"
  end

  create_table "kanban_moves", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "kanban_type_process_id", null: false
    t.bigint "from_process_id"
    t.bigint "to_process_id"
    t.string "source", null: false
    t.string "reason"
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.index ["account_id", "kanban_type_process_id", "created_at"], name: "index_kanban_moves_on_account_board_created"
    t.index ["conversation_id"], name: "index_kanban_moves_on_conversation_id"
    t.index ["kanban_type_process_id", "created_at"], name: "index_kanban_moves_on_kanban_type_process_id_and_created_at"
  end

  create_table "kanban_processes", force: :cascade do |t|
    t.string "type_process_name", null: false
    t.boolean "default", default: false
    t.boolean "is_system", default: false
    t.integer "position", default: 0
    t.bigint "account_id", null: false
    t.bigint "kanban_type_process_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "entry_triggers", default: [], null: false
    t.text "ai_criteria"
    t.integer "stage_kind", default: 0, null: false
    t.bigint "convert_case_type_id"
    t.index ["account_id"], name: "index_kanban_processes_on_account_id"
    t.index ["kanban_type_process_id"], name: "index_kanban_processes_on_kanban_type_process_id"
  end

  create_table "kanban_type_processes", force: :cascade do |t|
    t.string "process_name", null: false
    t.boolean "default", default: false
    t.boolean "is_system", default: false
    t.bigint "account_id", null: false
    t.datetime "created_at"
    t.datetime "updated_at"
    t.boolean "auto_move", default: false, null: false
    t.boolean "ai_move", default: false, null: false
    t.jsonb "entry_inbox_ids", default: [], null: false
    t.integer "cold_after_days"
    t.integer "discard_after_days"
    t.boolean "resolve_on_stale", default: false, null: false
    t.index ["account_id"], name: "index_kanban_type_processes_on_account_id"
    t.index ["account_id"], name: "unique_default_kanban_type_process_per_account", unique: true, where: "(\"default\" = true)"
  end

  create_table "knowledge_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "knowledge_source_id", null: false
    t.string "source_type", null: false
    t.integer "source_id", null: false
    t.string "title"
    t.text "content", null: false
    t.vector "embedding", limit: 1536
    t.jsonb "metadata", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "chunk_index", default: 0, null: false
    t.index ["account_id", "source_type", "source_id", "chunk_index"], name: "idx_knowledge_items_source", unique: true
    t.index ["account_id"], name: "index_knowledge_items_on_account_id"
    t.index ["knowledge_source_id"], name: "index_knowledge_items_on_knowledge_source_id"
  end

  create_table "knowledge_sources", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "source_type", null: false
    t.string "name", null: false
    t.jsonb "config", default: {}
    t.string "status", default: "active"
    t.datetime "last_synced_at", precision: nil
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "sync_status", default: "idle", null: false
    t.integer "sync_jobs_pending", default: 0, null: false
    t.index ["account_id", "source_type"], name: "idx_unique_native_knowledge_sources", unique: true, where: "((source_type)::text = ANY ((ARRAY['canned_response'::character varying, 'article'::character varying])::text[]))"
    t.index ["account_id", "source_type"], name: "index_knowledge_sources_on_account_id_and_source_type"
    t.index ["account_id"], name: "index_knowledge_sources_on_account_id"
  end

  create_table "labels", force: :cascade do |t|
    t.string "title"
    t.text "description"
    t.string "color", default: "#1f93ff", null: false
    t.boolean "show_on_sidebar"
    t.bigint "account_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_labels_on_account_id"
    t.index ["title", "account_id"], name: "index_labels_on_title_and_account_id", unique: true
  end

  create_table "license_plan_events", force: :cascade do |t|
    t.bigint "license_plan_id", null: false
    t.string "actor"
    t.string "summary", null: false
    t.jsonb "changes_made", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["license_plan_id"], name: "index_license_plan_events_on_license_plan_id"
  end

  create_table "license_plans", force: :cascade do |t|
    t.string "key", null: false
    t.string "name", null: false
    t.string "status", default: "on_sale", null: false
    t.jsonb "modules", default: [], null: false
    t.integer "users_included"
    t.boolean "extra_users", default: true, null: false
    t.jsonb "limits", default: {}, null: false
    t.integer "trial_days", default: 16, null: false
    t.bigint "next_plan_id"
    t.boolean "default_for_new", default: false, null: false
    t.boolean "free", default: false, null: false
    t.integer "price_cents"
    t.string "currency", default: "MXN", null: false
    t.string "period", default: "monthly", null: false
    t.date "offer_from"
    t.date "offer_until"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["default_for_new"], name: "index_license_plans_one_default", unique: true, where: "default_for_new"
    t.index ["key"], name: "index_license_plans_on_key", unique: true
    t.index ["next_plan_id"], name: "index_license_plans_on_next_plan_id"
  end

  create_table "macros", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "visibility", default: 0
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.jsonb "actions", default: {}, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_macros_on_account_id"
  end

  create_table "maintenance_plans", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "customer_asset_id"
    t.bigint "case_type_id", null: false
    t.bigint "assignee_id"
    t.string "title", null: false
    t.integer "every", default: 3, null: false
    t.integer "unit", default: 1, null: false
    t.date "next_due_on", null: false
    t.integer "lead_days", default: 7, null: false
    t.boolean "notify_customer", default: true, null: false
    t.boolean "active", default: true, null: false
    t.datetime "last_generated_at"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "organization_id"
    t.integer "every_usage"
    t.decimal "next_due_usage", precision: 12, scale: 1
    t.index ["account_id"], name: "index_maintenance_plans_on_account_id"
    t.index ["active", "next_due_on"], name: "index_maintenance_plans_on_active_and_next_due_on"
    t.index ["assignee_id"], name: "index_maintenance_plans_on_assignee_id"
    t.index ["case_type_id"], name: "index_maintenance_plans_on_case_type_id"
    t.index ["contact_id"], name: "index_maintenance_plans_on_contact_id"
    t.index ["customer_asset_id"], name: "index_maintenance_plans_on_customer_asset_id"
    t.index ["organization_id"], name: "index_maintenance_plans_on_organization_id"
  end

  create_table "mentions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.datetime "mentioned_at", precision: nil, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_mentions_on_account_id"
    t.index ["conversation_id"], name: "index_mentions_on_conversation_id"
    t.index ["user_id", "conversation_id"], name: "index_mentions_on_user_id_and_conversation_id", unique: true
    t.index ["user_id"], name: "index_mentions_on_user_id"
  end

  create_table "messages", id: :serial, force: :cascade do |t|
    t.text "content"
    t.integer "account_id", null: false
    t.integer "inbox_id", null: false
    t.integer "conversation_id", null: false
    t.integer "message_type", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "private", default: false, null: false
    t.integer "status", default: 0
    t.string "source_id"
    t.integer "content_type", default: 0, null: false
    t.json "content_attributes", default: {}
    t.string "sender_type"
    t.bigint "sender_id"
    t.jsonb "external_source_ids", default: {}
    t.jsonb "additional_attributes", default: {}
    t.text "processed_message_content"
    t.jsonb "sentiment", default: {}
    t.index "((additional_attributes -> 'campaign_id'::text))", name: "index_messages_on_additional_attributes_campaign_id", using: :gin
    t.index ["account_id", "created_at", "message_type"], name: "index_messages_on_account_created_type"
    t.index ["account_id", "inbox_id"], name: "index_messages_on_account_id_and_inbox_id"
    t.index ["account_id"], name: "index_messages_on_account_id"
    t.index ["content"], name: "index_messages_on_content", opclass: :gin_trgm_ops, using: :gin
    t.index ["conversation_id", "account_id", "message_type", "created_at"], name: "index_messages_on_conversation_account_type_created"
    t.index ["conversation_id"], name: "index_messages_on_conversation_id"
    t.index ["created_at"], name: "index_messages_on_created_at"
    t.index ["inbox_id"], name: "index_messages_on_inbox_id"
    t.index ["sender_type", "sender_id"], name: "index_messages_on_sender_type_and_sender_id"
    t.index ["source_id"], name: "index_messages_on_source_id"
  end

  create_table "motor2_reports", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "tracking_template_id"
    t.bigint "user_id"
    t.string "kind", null: false
    t.string "status", default: "new", null: false
    t.jsonb "turns", default: [], null: false
    t.text "reply"
    t.text "expected"
    t.text "diagnosis"
    t.jsonb "trace", default: {}, null: false
    t.datetime "fixed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_motor2_reports_on_account_id"
    t.index ["status"], name: "index_motor2_reports_on_status"
    t.index ["tracking_template_id"], name: "index_motor2_reports_on_tracking_template_id"
    t.index ["user_id"], name: "index_motor2_reports_on_user_id"
  end

  create_table "motor2_tests", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "tracking_template_id", null: false
    t.string "name", null: false
    t.jsonb "turns", default: [], null: false
    t.text "expected"
    t.string "origin", default: "manual", null: false
    t.jsonb "last_run", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_motor2_tests_on_account_id"
    t.index ["tracking_template_id"], name: "index_motor2_tests_on_tracking_template_id"
  end

  create_table "motor2_versions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "tracking_template_id", null: false
    t.bigint "user_id"
    t.integer "version", null: false
    t.string "source", default: "manual", null: false
    t.string "note"
    t.jsonb "snapshot", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["account_id"], name: "index_motor2_versions_on_account_id"
    t.index ["tracking_template_id", "version"], name: "index_motor2_versions_on_tracking_template_id_and_version", unique: true
    t.index ["tracking_template_id"], name: "index_motor2_versions_on_tracking_template_id"
    t.index ["user_id"], name: "index_motor2_versions_on_user_id"
  end

  create_table "notes", force: :cascade do |t|
    t.text "content", null: false
    t.bigint "account_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "user_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "is_for_ia", default: false, null: false
    t.index ["account_id"], name: "index_notes_on_account_id"
    t.index ["contact_id", "is_for_ia"], name: "index_notes_on_contact_id_and_is_for_ia"
    t.index ["contact_id"], name: "index_notes_on_contact_id"
    t.index ["user_id"], name: "index_notes_on_user_id"
  end

  create_table "notification_settings", force: :cascade do |t|
    t.integer "account_id"
    t.integer "user_id"
    t.integer "email_flags", default: 0, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "push_flags", default: 0, null: false
    t.index ["account_id", "user_id"], name: "by_account_user", unique: true
  end

  create_table "notification_subscriptions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "subscription_type", null: false
    t.jsonb "subscription_attributes", default: {}, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.text "identifier"
    t.index ["identifier"], name: "index_notification_subscriptions_on_identifier", unique: true
    t.index ["user_id"], name: "index_notification_subscriptions_on_user_id"
  end

  create_table "notifications", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.integer "notification_type", null: false
    t.string "primary_actor_type", null: false
    t.bigint "primary_actor_id", null: false
    t.string "secondary_actor_type"
    t.bigint "secondary_actor_id"
    t.datetime "read_at", precision: nil
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.datetime "snoozed_until"
    t.datetime "last_activity_at", default: -> { "CURRENT_TIMESTAMP" }
    t.jsonb "meta", default: {}
    t.index ["account_id"], name: "index_notifications_on_account_id"
    t.index ["created_at"], name: "index_notifications_on_created_at"
    t.index ["last_activity_at"], name: "index_notifications_on_last_activity_at"
    t.index ["primary_actor_type", "primary_actor_id"], name: "uniq_primary_actor_per_account_notifications"
    t.index ["secondary_actor_type", "secondary_actor_id"], name: "uniq_secondary_actor_per_account_notifications"
    t.index ["user_id"], name: "index_notifications_on_user_id"
  end

  create_table "obligation_assignments", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "obligation_type_id", null: false
    t.bigint "organization_id"
    t.bigint "contact_id"
    t.bigint "user_id"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_obligation_assignments_on_account_id"
    t.index ["contact_id"], name: "index_obligation_assignments_on_contact_id"
    t.index ["obligation_type_id"], name: "index_obligation_assignments_on_obligation_type_id"
    t.index ["organization_id"], name: "index_obligation_assignments_on_organization_id"
  end

  create_table "obligation_types", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "frequency", default: "monthly", null: false
    t.integer "due_day", default: 17, null: false
    t.integer "due_month"
    t.string "preset"
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "name"], name: "index_obligation_types_on_account_id_and_name", unique: true
    t.index ["account_id"], name: "index_obligation_types_on_account_id"
  end

  create_table "organization_events", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "user_id"
    t.string "action", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["organization_id"], name: "index_organization_events_on_organization_id"
    t.index ["user_id"], name: "index_organization_events_on_user_id"
  end

  create_table "organizations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "stage", default: 0, null: false
    t.integer "kind", default: 0, null: false
    t.string "tax_id"
    t.string "website"
    t.string "email_domain"
    t.string "phone_number"
    t.text "address"
    t.bigint "owner_id"
    t.jsonb "custom_attributes", default: {}, null: false
    t.text "notes"
    t.datetime "became_prospect_at"
    t.datetime "became_customer_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "hourly_rate", precision: 14, scale: 2
    t.boolean "internal_use", default: false, null: false
    t.bigint "payment_term_id"
    t.string "key", limit: 20
    t.string "legal_name", limit: 100
    t.string "email"
    t.string "invoice_email"
    t.string "cfdi_use", limit: 4
    t.string "sat_payment_form", limit: 3
    t.boolean "charge_taxes", default: true, null: false
    t.boolean "withholds_taxes", default: false, null: false
    t.decimal "credit_limit", precision: 14, scale: 2, default: "0.0", null: false
    t.bigint "currency_id"
    t.string "status", limit: 1, default: "A", null: false
    t.date "suspended_on"
    t.string "suspension_reason", limit: 250
    t.boolean "respect_seller", default: false, null: false
    t.bigint "customer_type_id"
    t.bigint "rating_id"
    t.bigint "industry_id"
    t.bigint "origin_id"
    t.bigint "zone_id"
    t.bigint "collector_id"
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.bigint "primary_contact_id"
    t.string "erp_id"
    t.datetime "erp_synced_at"
    t.bigint "crmzeus_id"
    t.bigint "crmzeus_key_id"
    t.bigint "crmzeus_address_id"
    t.datetime "crmzeus_synced_at"
    t.text "crmzeus_error"
    t.index "account_id, lower((key)::text)", name: "index_organizations_unique_key", unique: true, where: "(key IS NOT NULL)"
    t.index "account_id, lower((name)::text)", name: "index_organizations_unique_company_name", unique: true, where: "(kind = 0)"
    t.index ["account_id", "crmzeus_id"], name: "index_organizations_on_crmzeus_id", unique: true, where: "(crmzeus_id IS NOT NULL)"
    t.index ["account_id", "erp_id"], name: "index_organizations_on_erp_id", unique: true, where: "(erp_id IS NOT NULL)"
    t.index ["account_id", "stage"], name: "index_organizations_on_account_id_and_stage"
    t.index ["account_id", "tax_id"], name: "index_organizations_on_account_id_and_tax_id", unique: true, where: "(tax_id IS NOT NULL)"
    t.index ["account_id"], name: "index_organizations_internal_use", where: "internal_use"
    t.index ["account_id"], name: "index_organizations_on_account_id"
    t.index ["owner_id"], name: "index_organizations_on_owner_id"
    t.index ["payment_term_id"], name: "index_organizations_on_payment_term_id"
    t.index ["primary_contact_id"], name: "index_organizations_on_primary_contact_id"
  end

  create_table "part_orders", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_ticket_id", null: false
    t.bigint "catalog_item_id"
    t.bigint "user_id"
    t.string "description", null: false
    t.decimal "quantity", precision: 12, scale: 2, default: "1.0", null: false
    t.string "supplier"
    t.decimal "unit_cost", precision: 14, scale: 2
    t.date "expected_on"
    t.integer "status", default: 0, null: false
    t.datetime "arrived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "quote_id"
    t.bigint "delivery_task_id"
    t.datetime "customer_notified_at"
    t.index ["account_id"], name: "index_part_orders_on_account_id"
    t.index ["case_ticket_id"], name: "index_part_orders_on_case_ticket_id"
    t.index ["catalog_item_id"], name: "index_part_orders_on_catalog_item_id"
    t.index ["user_id"], name: "index_part_orders_on_user_id"
  end

  create_table "payment_claims", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "receivable_customer_id", null: false
    t.bigint "conversation_id"
    t.bigint "message_id"
    t.decimal "amount", precision: 14, scale: 2
    t.string "note"
    t.string "status", default: "pending", null: false
    t.bigint "reviewed_by_id"
    t.datetime "reviewed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_payment_claims_on_account_id"
    t.index ["receivable_customer_id"], name: "index_payment_claims_on_receivable_customer_id"
  end

  create_table "payment_promises", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "receivable_customer_id", null: false
    t.bigint "conversation_id"
    t.date "promised_on", null: false
    t.decimal "amount", precision: 14, scale: 2
    t.string "status", default: "pending", null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_payment_promises_on_account_id"
    t.index ["receivable_customer_id"], name: "index_payment_promises_on_receivable_customer_id"
  end

  create_table "payment_term_installments", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "payment_term_id", null: false
    t.integer "days", default: 0, null: false
    t.decimal "percent", precision: 5, scale: 2, default: "100.0", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_payment_term_installments_on_account_id"
    t.index ["payment_term_id"], name: "index_payment_term_installments_on_payment_term_id"
  end

  create_table "payment_terms", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 60, null: false
    t.boolean "active", default: true, null: false
    t.boolean "is_default", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "early_payment_discount_percent", precision: 5, scale: 2, default: "0.0", null: false
    t.integer "early_payment_days", default: 0, null: false
    t.index "account_id, lower((name)::text)", name: "index_payment_terms_on_account_and_name", unique: true
    t.index ["account_id"], name: "index_payment_terms_on_account_id"
  end

  create_table "platform_app_permissibles", force: :cascade do |t|
    t.bigint "platform_app_id", null: false
    t.string "permissible_type", null: false
    t.bigint "permissible_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["permissible_type", "permissible_id"], name: "index_platform_app_permissibles_on_permissibles"
    t.index ["platform_app_id", "permissible_id", "permissible_type"], name: "unique_permissibles_index", unique: true
    t.index ["platform_app_id"], name: "index_platform_app_permissibles_on_platform_app_id"
  end

  create_table "platform_apps", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "portal_chat_messages", force: :cascade do |t|
    t.bigint "portal_chat_id", null: false
    t.string "role", null: false
    t.text "content", null: false
    t.jsonb "article_ids", default: [], null: false
    t.boolean "answered"
    t.string "rating"
    t.text "reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "reviewed_at"
    t.bigint "reviewed_by_id"
    t.integer "attempt", default: 0, null: false
    t.bigint "retry_of_id"
    t.boolean "gap_counted", default: false, null: false
    t.bigint "case_ticket_id"
    t.jsonb "choices", default: [], null: false
    t.boolean "support", default: false, null: false
    t.jsonb "fix_proposals", default: [], null: false
    t.bigint "support_account_id"
    t.string "author_name"
    t.bigint "support_session_id"
    t.bigint "channel_test_id"
    t.bigint "support_fault_notice_id"
    t.bigint "support_investigation_id"
    t.index ["case_ticket_id"], name: "index_portal_chat_messages_on_case_ticket_id"
    t.index ["channel_test_id"], name: "index_portal_chat_messages_on_channel_test_id"
    t.index ["portal_chat_id"], name: "index_portal_chat_messages_on_portal_chat_id"
    t.index ["rating", "created_at"], name: "index_portal_chat_messages_on_rating_and_created_at"
    t.index ["retry_of_id"], name: "index_portal_chat_messages_on_retry_of_id"
    t.index ["support_fault_notice_id"], name: "index_portal_chat_messages_on_support_fault_notice_id"
    t.index ["support_investigation_id"], name: "index_portal_chat_messages_on_support_investigation_id"
    t.index ["support_session_id"], name: "index_portal_chat_messages_on_support_session_id"
  end

  create_table "portal_chats", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "portal_id", null: false
    t.string "visitor_key", null: false
    t.bigint "user_id"
    t.string "author_name"
    t.string "author_email"
    t.integer "questions_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "support_account_id"
    t.bigint "support_session_id"
    t.text "support_problem"
    t.string "title"
    t.datetime "last_message_at"
    t.datetime "hidden_at"
    t.text "summary"
    t.bigint "summary_until_id"
    t.bigint "conversation_id"
    t.index ["conversation_id"], name: "index_portal_chats_on_conversation_id"
    t.index ["portal_id", "updated_at"], name: "index_portal_chats_on_portal_id_and_updated_at"
    t.index ["portal_id", "visitor_key"], name: "index_portal_chats_on_portal_id_and_visitor_key"
  end

  create_table "portal_comment_votes", force: :cascade do |t|
    t.bigint "portal_comment_id", null: false
    t.string "voter_key", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["portal_comment_id", "voter_key"], name: "index_portal_comment_votes_on_portal_comment_id_and_voter_key", unique: true
  end

  create_table "portal_comments", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "portal_id", null: false
    t.bigint "article_id", null: false
    t.bigint "parent_id"
    t.string "kind", default: "opinion", null: false
    t.text "body", null: false
    t.string "status", default: "pending", null: false
    t.boolean "solution", default: false, null: false
    t.integer "votes_count", default: 0, null: false
    t.string "author_name", null: false
    t.bigint "user_id"
    t.string "author_email"
    t.bigint "moderated_by_id"
    t.datetime "moderated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_portal_comments_on_account_id"
    t.index ["article_id", "status", "created_at"], name: "index_portal_comments_on_article_id_and_status_and_created_at"
    t.index ["parent_id"], name: "index_portal_comments_on_parent_id"
    t.index ["portal_id", "status"], name: "index_portal_comments_on_portal_id_and_status"
    t.index ["user_id"], name: "index_portal_comments_on_user_id"
  end

  create_table "portal_members", force: :cascade do |t|
    t.bigint "portal_id"
    t.bigint "user_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["portal_id", "user_id"], name: "index_portal_members_on_portal_id_and_user_id", unique: true
    t.index ["user_id", "portal_id"], name: "index_portal_members_on_user_id_and_portal_id", unique: true
  end

  create_table "portals", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.string "custom_domain"
    t.string "color"
    t.string "homepage_link"
    t.string "page_title"
    t.text "header_text"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.jsonb "config", default: {"allowed_locales"=>["en"]}
    t.boolean "archived", default: false
    t.bigint "channel_web_widget_id"
    t.index ["channel_web_widget_id"], name: "index_portals_on_channel_web_widget_id"
    t.index ["custom_domain"], name: "index_portals_on_custom_domain", unique: true
    t.index ["slug"], name: "index_portals_on_slug", unique: true
  end

  create_table "portals_members", id: false, force: :cascade do |t|
    t.bigint "portal_id", null: false
    t.bigint "user_id", null: false
    t.index ["portal_id", "user_id"], name: "index_portals_members_on_portal_id_and_user_id", unique: true
    t.index ["portal_id"], name: "index_portals_members_on_portal_id"
    t.index ["user_id"], name: "index_portals_members_on_user_id"
  end

  create_table "prospect_lists", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "tracking_campaign_id"
    t.bigint "uploaded_by_id"
    t.string "name", null: false
    t.integer "cleanup_days", default: 30, null: false
    t.jsonb "stats", default: {}, null: false
    t.datetime "cleaned_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_prospect_lists_on_account_id"
    t.index ["tracking_campaign_id"], name: "index_prospect_lists_on_tracking_campaign_id"
  end

  create_table "published_prompt_files", force: :cascade do |t|
    t.bigint "published_prompt_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["published_prompt_id", "name"], name: "index_published_prompt_files_on_published_prompt_id_and_name", unique: true
    t.index ["published_prompt_id"], name: "index_published_prompt_files_on_published_prompt_id"
  end

  create_table "published_prompts", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.bigint "tracking_template_id"
    t.string "title", null: false
    t.string "objective", null: false
    t.text "description"
    t.string "category"
    t.text "ai_context"
    t.text "prompt", null: false
    t.jsonb "keyword_actions", default: [], null: false
    t.jsonb "settings", default: {}, null: false
    t.jsonb "requirements", default: [], null: false
    t.integer "version", default: 1, null: false
    t.string "status", default: "published", null: false
    t.integer "downloads_count", default: 0, null: false
    t.datetime "published_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "variables", default: [], null: false
    t.index ["account_id"], name: "index_published_prompts_on_account_id"
    t.index ["status", "category"], name: "index_published_prompts_on_status_and_category"
    t.index ["tracking_template_id"], name: "index_published_prompts_on_tracking_template_id", unique: true
    t.index ["user_id"], name: "index_published_prompts_on_user_id"
  end

  create_table "quote_formats", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.boolean "is_default", default: false, null: false
    t.jsonb "settings", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_quote_formats_on_account_id"
  end

  create_table "quote_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "quote_id", null: false
    t.bigint "catalog_item_id"
    t.string "description", null: false
    t.integer "kind"
    t.string "unit"
    t.decimal "quantity", precision: 12, scale: 2, default: "1.0", null: false
    t.decimal "unit_price", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "discount_percent", precision: 5, scale: 2, default: "0.0", null: false
    t.decimal "tax_percent", precision: 5, scale: 2, default: "0.0", null: false
    t.decimal "total", precision: 14, scale: 2, default: "0.0", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "tax_rate_id"
    t.jsonb "withholdings", default: [], null: false
    t.boolean "accepted"
    t.jsonb "extra_taxes", default: [], null: false
    t.jsonb "components", default: [], null: false
    t.string "source_currency", limit: 3
    t.decimal "source_unit_price", precision: 14, scale: 2
    t.decimal "unit_cost", precision: 14, scale: 2
    t.index ["account_id"], name: "index_quote_items_on_account_id"
    t.index ["catalog_item_id"], name: "index_quote_items_on_catalog_item_id"
    t.index ["quote_id"], name: "index_quote_items_on_quote_id"
  end

  create_table "quote_milestones", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "quote_id", null: false
    t.integer "position", default: 0, null: false
    t.string "label", null: false
    t.decimal "percent", precision: 6, scale: 2
    t.decimal "amount", precision: 14, scale: 2, default: "0.0", null: false
    t.string "due_kind", default: "manual", null: false
    t.date "due_on"
    t.string "status", default: "pending", null: false
    t.datetime "notified_at"
    t.datetime "paid_at"
    t.bigint "receivable_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_quote_milestones_on_account_id"
    t.index ["quote_id"], name: "index_quote_milestones_on_quote_id"
  end

  create_table "quotes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "number", null: false
    t.integer "version", default: 1, null: false
    t.bigint "parent_quote_id"
    t.bigint "contact_id", null: false
    t.bigint "assignee_id"
    t.bigint "opportunity_id"
    t.bigint "origin_ticket_id"
    t.integer "status", default: 0, null: false
    t.bigint "outcome_reason_id"
    t.text "outcome_note"
    t.date "postponed_until"
    t.string "currency", limit: 3, default: "MXN", null: false
    t.decimal "subtotal", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "discount_total", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "tax_total", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "total", precision: 14, scale: 2, default: "0.0", null: false
    t.date "valid_until"
    t.text "terms"
    t.text "notes"
    t.datetime "sent_at"
    t.datetime "viewed_at"
    t.datetime "decided_at"
    t.string "accepted_by_name"
    t.text "accepted_signature"
    t.string "public_token", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "organization_id"
    t.boolean "apply_withholdings", default: false, null: false
    t.decimal "withholding_total", precision: 14, scale: 2, default: "0.0", null: false
    t.bigint "quote_format_id"
    t.string "order_status"
    t.bigint "route_visit_id"
    t.string "client_ref"
    t.bigint "payment_term_id"
    t.string "payment_term_name", limit: 60
    t.bigint "general_condition_id"
    t.text "general_condition_text"
    t.boolean "terms_legacy", default: false, null: false
    t.bigint "price_list_id"
    t.jsonb "exchange_rates", default: {}, null: false
    t.index ["account_id", "client_ref"], name: "index_quotes_on_account_id_and_client_ref", unique: true, where: "(client_ref IS NOT NULL)"
    t.index ["account_id", "number", "version"], name: "index_quotes_on_account_id_and_number_and_version", unique: true
    t.index ["account_id", "order_status"], name: "index_quotes_on_account_id_and_order_status"
    t.index ["account_id", "status"], name: "index_quotes_on_account_id_and_status"
    t.index ["account_id"], name: "index_quotes_on_account_id"
    t.index ["assignee_id"], name: "index_quotes_on_assignee_id"
    t.index ["contact_id"], name: "index_quotes_on_contact_id"
    t.index ["general_condition_id"], name: "index_quotes_on_general_condition_id"
    t.index ["opportunity_id"], name: "index_quotes_on_opportunity_id"
    t.index ["organization_id"], name: "index_quotes_on_organization_id"
    t.index ["origin_ticket_id"], name: "index_quotes_on_origin_ticket_id"
    t.index ["outcome_reason_id"], name: "index_quotes_on_outcome_reason_id"
    t.index ["parent_quote_id"], name: "index_quotes_on_parent_quote_id"
    t.index ["payment_term_id"], name: "index_quotes_on_payment_term_id"
    t.index ["price_list_id"], name: "index_quotes_on_price_list_id"
    t.index ["public_token"], name: "index_quotes_on_public_token", unique: true
    t.index ["quote_format_id"], name: "index_quotes_on_quote_format_id"
  end

  create_table "ready_agent_sessions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "ready_agent_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "contact_id"
    t.string "status", default: "active", null: false
    t.text "outcome"
    t.jsonb "answers", default: {}, null: false
    t.jsonb "log", default: [], null: false
    t.text "last_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "case_meeting_id"
    t.index ["account_id"], name: "index_ready_agent_sessions_on_account_id"
    t.index ["case_meeting_id"], name: "index_ready_agent_sessions_on_case_meeting_id"
    t.index ["contact_id"], name: "index_ready_agent_sessions_on_contact_id"
    t.index ["conversation_id"], name: "index_ready_agent_sessions_live_per_conversation", unique: true, where: "((status)::text = ANY ((ARRAY['active'::character varying, 'paused'::character varying])::text[]))"
    t.index ["conversation_id"], name: "index_ready_agent_sessions_on_conversation_id"
    t.index ["ready_agent_id"], name: "index_ready_agent_sessions_on_ready_agent_id"
  end

  create_table "ready_agents", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "kind", null: false
    t.string "name", null: false
    t.boolean "enabled", default: false, null: false
    t.bigint "inbox_ids", default: [], null: false, array: true
    t.jsonb "settings", default: {}, null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_ready_agents_on_account_id"
    t.index ["created_by_id"], name: "index_ready_agents_on_created_by_id"
  end

  create_table "receivable_customers", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "external_key", null: false
    t.string "name", null: false
    t.string "rfc"
    t.string "contact_name"
    t.string "phone"
    t.string "email"
    t.bigint "collector_id"
    t.bigint "organization_id"
    t.bigint "contact_id"
    t.string "link_status", default: "pending", null: false
    t.datetime "last_contacted_at"
    t.integer "touches", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "external_key"], name: "index_receivable_customers_on_account_id_and_external_key", unique: true
    t.index ["account_id", "link_status"], name: "index_receivable_customers_on_account_id_and_link_status"
    t.index ["account_id"], name: "index_receivable_customers_on_account_id"
    t.index ["contact_id"], name: "index_receivable_customers_on_contact_id"
  end

  create_table "receivable_events", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "receivable_id", null: false
    t.bigint "receivable_import_id"
    t.string "kind", null: false
    t.decimal "amount", precision: 14, scale: 2
    t.datetime "created_at", null: false
    t.bigint "user_id"
    t.string "payment_method"
    t.date "paid_on"
    t.string "note"
    t.index ["account_id"], name: "index_receivable_events_on_account_id"
    t.index ["receivable_id"], name: "index_receivable_events_on_receivable_id"
  end

  create_table "receivable_imports", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.string "source", default: "upload", null: false
    t.string "source_ref"
    t.jsonb "stats", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_receivable_imports_on_account_id"
  end

  create_table "receivables", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "receivable_customer_id", null: false
    t.string "source", default: "upload", null: false
    t.string "folio", null: false
    t.date "issued_on"
    t.date "due_on", null: false
    t.decimal "total", precision: 14, scale: 2
    t.decimal "balance", precision: 14, scale: 2, default: "0.0", null: false
    t.string "currency", default: "MXN", null: false
    t.string "status", default: "open", null: false
    t.datetime "paid_at"
    t.datetime "disputed_at"
    t.datetime "claimed_at"
    t.bigint "last_import_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "receivable_customer_id", "folio"], name: "index_receivables_on_customer_folio", unique: true
    t.index ["account_id", "status", "due_on"], name: "index_receivables_on_account_id_and_status_and_due_on"
    t.index ["account_id"], name: "index_receivables_on_account_id"
    t.index ["receivable_customer_id"], name: "index_receivables_on_receivable_customer_id"
  end

  create_table "related_categories", force: :cascade do |t|
    t.bigint "category_id"
    t.bigint "related_category_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["category_id", "related_category_id"], name: "index_related_categories_on_category_id_and_related_category_id", unique: true
    t.index ["related_category_id", "category_id"], name: "index_related_categories_on_related_category_id_and_category_id", unique: true
  end

  create_table "reporting_events", force: :cascade do |t|
    t.string "name"
    t.float "value"
    t.integer "account_id"
    t.integer "inbox_id"
    t.integer "user_id"
    t.integer "conversation_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.float "value_in_business_hours"
    t.datetime "event_start_time", precision: nil
    t.datetime "event_end_time", precision: nil
    t.index ["account_id", "name", "created_at"], name: "reporting_events__account_id__name__created_at"
    t.index ["account_id"], name: "index_reporting_events_on_account_id"
    t.index ["conversation_id"], name: "index_reporting_events_on_conversation_id"
    t.index ["created_at"], name: "index_reporting_events_on_created_at"
    t.index ["inbox_id"], name: "index_reporting_events_on_inbox_id"
    t.index ["name"], name: "index_reporting_events_on_name"
    t.index ["user_id"], name: "index_reporting_events_on_user_id"
  end

  create_table "route_visits", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "sales_route_id"
    t.bigint "user_id", null: false
    t.bigint "contact_id", null: false
    t.date "visit_on", null: false
    t.string "status", default: "pending", null: false
    t.string "no_sale_reason"
    t.bigint "quote_id"
    t.datetime "checked_in_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "visit_on"], name: "index_route_visits_on_account_id_and_visit_on"
    t.index ["account_id"], name: "index_route_visits_on_account_id"
    t.index ["user_id", "visit_on", "contact_id"], name: "index_route_visits_on_user_id_and_visit_on_and_contact_id", unique: true
  end

  create_table "sales_budget_lines", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.date "period", null: false
    t.string "currency", limit: 3, default: "MXN", null: false
    t.decimal "amount", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "quantity", precision: 12, scale: 2
    t.bigint "user_id"
    t.bigint "organization_id"
    t.bigint "contact_id"
    t.bigint "product_line_id"
    t.bigint "catalog_item_id"
    t.string "note"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, period, currency, COALESCE(user_id, (0)::bigint), COALESCE(organization_id, (0)::bigint), COALESCE(contact_id, (0)::bigint), COALESCE(product_line_id, (0)::bigint), COALESCE(catalog_item_id, (0)::bigint)", name: "index_sales_budget_lines_unique_dimensions", unique: true
    t.index ["account_id", "period"], name: "index_sales_budget_lines_on_account_id_and_period"
    t.index ["account_id", "user_id", "period"], name: "index_sales_budget_lines_on_account_id_and_user_id_and_period"
    t.index ["catalog_item_id"], name: "index_sales_budget_lines_on_catalog_item_id"
    t.index ["contact_id"], name: "index_sales_budget_lines_on_contact_id"
    t.index ["organization_id"], name: "index_sales_budget_lines_on_organization_id"
    t.index ["product_line_id"], name: "index_sales_budget_lines_on_product_line_id"
  end

  create_table "sales_route_stops", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "sales_route_id", null: false
    t.bigint "contact_id", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_sales_route_stops_on_account_id"
    t.index ["sales_route_id", "contact_id"], name: "index_sales_route_stops_on_sales_route_id_and_contact_id", unique: true
    t.index ["sales_route_id"], name: "index_sales_route_stops_on_sales_route_id"
  end

  create_table "sales_routes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.bigint "user_id"
    t.integer "weekdays", default: [], null: false, array: true
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_sales_routes_on_account_id"
    t.index ["user_id"], name: "index_sales_routes_on_user_id"
  end

  create_table "scheduled_messages", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "user_id", null: false
    t.text "content", null: false
    t.datetime "scheduled_at", precision: nil, null: false
    t.boolean "sent", default: false
    t.datetime "sent_at", precision: nil
    t.string "message_type", default: "outgoing"
    t.json "additional_attributes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "template_name"
    t.string "template_language"
    t.string "template_category"
    t.string "template_namespace"
    t.json "template_params"
    t.boolean "is_template", default: false
    t.index ["account_id"], name: "index_scheduled_messages_on_account_id"
    t.index ["conversation_id"], name: "index_scheduled_messages_on_conversation_id"
    t.index ["scheduled_at"], name: "index_scheduled_messages_on_scheduled_at"
    t.index ["sent"], name: "index_scheduled_messages_on_sent"
    t.index ["user_id"], name: "index_scheduled_messages_on_user_id"
  end

  create_table "sla_events", force: :cascade do |t|
    t.bigint "applied_sla_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.bigint "sla_policy_id", null: false
    t.bigint "inbox_id", null: false
    t.integer "event_type"
    t.jsonb "meta", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_sla_events_on_account_id"
    t.index ["applied_sla_id"], name: "index_sla_events_on_applied_sla_id"
    t.index ["conversation_id"], name: "index_sla_events_on_conversation_id"
    t.index ["inbox_id"], name: "index_sla_events_on_inbox_id"
    t.index ["sla_policy_id"], name: "index_sla_events_on_sla_policy_id"
  end

  create_table "sla_policies", force: :cascade do |t|
    t.string "name", null: false
    t.float "first_response_time_threshold"
    t.float "next_response_time_threshold"
    t.boolean "only_during_business_hours", default: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "description"
    t.float "resolution_time_threshold"
    t.index ["account_id"], name: "index_sla_policies_on_account_id"
  end

  create_table "support_channel_inboxes", force: :cascade do |t|
    t.bigint "inbox_id", null: false
    t.boolean "active", default: false, null: false
    t.bigint "changed_by_id"
    t.datetime "changed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["inbox_id"], name: "index_support_channel_inboxes_on_inbox_id", unique: true
  end

  create_table "support_channel_links", force: :cascade do |t|
    t.bigint "contact_inbox_id", null: false
    t.bigint "user_id", null: false
    t.string "source_id", null: false
    t.datetime "last_used_at", null: false
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["contact_inbox_id"], name: "index_support_channel_links_current", unique: true, where: "(revoked_at IS NULL)"
    t.index ["user_id"], name: "index_support_channel_links_on_user_id"
  end

  create_table "support_error_events", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.string "http_method", null: false
    t.string "resource", null: false
    t.string "action", null: false
    t.integer "status", null: false
    t.string "reason", null: false
    t.string "message"
    t.jsonb "fields", default: [], null: false
    t.string "screen"
    t.bigint "record_id"
    t.integer "occurrences", default: 1, null: false
    t.datetime "last_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "user_id", "last_at"], name: "index_support_error_events_by_person"
    t.index ["last_at"], name: "index_support_error_events_on_last_at"
  end

  create_table "support_fault_notices", force: :cascade do |t|
    t.bigint "case_ticket_id", null: false
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.bigint "support_session_id"
    t.bigint "portal_chat_id"
    t.text "content", null: false
    t.datetime "fixed_at", null: false
    t.datetime "sent_at"
    t.jsonb "via", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "answer"
    t.datetime "answered_at"
    t.index ["account_id"], name: "index_support_fault_notices_on_account_id"
    t.index ["case_ticket_id", "user_id", "fixed_at"], name: "index_support_fault_notices_once", unique: true
    t.index ["portal_chat_id"], name: "index_support_fault_notices_on_portal_chat_id"
    t.index ["support_session_id"], name: "index_support_fault_notices_on_support_session_id"
    t.index ["user_id"], name: "index_support_fault_notices_on_user_id"
  end

  create_table "support_fix_logs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.bigint "support_session_id"
    t.string "fix_key", null: false
    t.string "finding_code"
    t.jsonb "params", default: {}, null: false
    t.jsonb "before", default: {}, null: false
    t.jsonb "after", default: {}, null: false
    t.string "source", default: "panel", null: false
    t.datetime "undone_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "created_at"], name: "index_support_fix_logs_on_account_id_and_created_at"
    t.index ["support_session_id"], name: "index_support_fix_logs_on_support_session_id"
  end

  create_table "support_internal_errors", force: :cascade do |t|
    t.string "fingerprint", null: false
    t.bigint "account_id"
    t.bigint "conversation_id"
    t.bigint "message_id"
    t.bigint "tracking_template_id"
    t.string "source", null: false
    t.string "level", default: "error", null: false
    t.string "place"
    t.string "error_class", null: false
    t.string "message"
    t.jsonb "frames", default: [], null: false
    t.string "app_version"
    t.integer "occurrences", default: 1, null: false
    t.datetime "first_at", null: false
    t.datetime "last_at", null: false
    t.index ["account_id", "last_at"], name: "index_support_internal_errors_on_account_id_and_last_at"
    t.index ["conversation_id"], name: "index_support_internal_errors_on_conversation_id"
    t.index ["fingerprint"], name: "index_support_internal_errors_on_fingerprint", unique: true
    t.index ["last_at"], name: "index_support_internal_errors_on_last_at"
  end

  create_table "support_investigation_steps", force: :cascade do |t|
    t.bigint "support_investigation_id", null: false
    t.string "tool", null: false
    t.jsonb "params", default: {}, null: false
    t.string "status", null: false
    t.integer "output_chars", default: 0, null: false
    t.integer "duration_ms", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["support_investigation_id"], name: "index_support_investigation_steps_on_support_investigation_id"
  end

  create_table "support_investigations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_ticket_id"
    t.bigint "requested_by_id"
    t.string "status", default: "running", null: false
    t.string "stop_reason"
    t.integer "steps_count", default: 0, null: false
    t.decimal "cost_usd", precision: 10, scale: 5, default: "0.0", null: false
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "confidence"
    t.string "verdict"
    t.bigint "support_session_id"
    t.jsonb "result"
    t.datetime "delivered_at"
    t.index ["case_ticket_id", "created_at"], name: "index_support_investigations_on_case_ticket_id_and_created_at"
    t.index ["created_at"], name: "index_support_investigations_on_created_at"
    t.index ["support_session_id"], name: "index_support_investigations_on_support_session_id"
  end

  create_table "support_sessions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.string "source", default: "panel", null: false
    t.string "topic"
    t.text "problem", null: false
    t.string "status", default: "open", null: false
    t.jsonb "checks", default: [], null: false
    t.jsonb "findings", default: [], null: false
    t.jsonb "suggested_solution_ids", default: [], null: false
    t.bigint "solution_id"
    t.text "resolution"
    t.bigint "case_ticket_id"
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "still_failing_count", default: 0, null: false
    t.index ["account_id", "created_at"], name: "index_support_sessions_on_account_id_and_created_at"
    t.index ["account_id"], name: "index_support_sessions_on_account_id"
    t.index ["case_ticket_id"], name: "index_support_sessions_on_case_ticket_id"
    t.index ["solution_id"], name: "index_support_sessions_on_solution_id"
    t.index ["status", "created_at"], name: "index_support_sessions_on_status_and_created_at"
    t.index ["user_id"], name: "index_support_sessions_on_user_id"
  end

  create_table "support_solutions", force: :cascade do |t|
    t.string "topic", null: false
    t.string "signature", null: false
    t.jsonb "codes", default: [], null: false
    t.string "title", null: false
    t.text "steps", null: false
    t.string "source", default: "catalog", null: false
    t.string "status", default: "pending", null: false
    t.integer "worked_count", default: 0, null: false
    t.integer "failed_count", default: 0, null: false
    t.jsonb "account_ids", default: [], null: false
    t.bigint "reviewed_by_id"
    t.datetime "reviewed_at"
    t.datetime "last_suggested_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["signature"], name: "index_support_solutions_catalog_signature", unique: true, where: "((source)::text = 'catalog'::text)"
    t.index ["codes"], name: "index_support_solutions_on_codes", using: :gin
    t.index ["reviewed_by_id"], name: "index_support_solutions_on_reviewed_by_id"
    t.index ["signature", "status"], name: "index_support_solutions_on_signature_and_status"
  end

  create_table "survey_invitations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "survey_id", null: false
    t.bigint "survey_trigger_id"
    t.bigint "contact_id"
    t.bigint "organization_id"
    t.bigint "case_ticket_id"
    t.bigint "evaluated_user_id"
    t.string "source_type"
    t.bigint "source_id"
    t.string "token", null: false
    t.string "channel"
    t.integer "status", default: 0, null: false
    t.string "note"
    t.datetime "send_at"
    t.datetime "sent_at"
    t.datetime "answered_at"
    t.datetime "expires_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "contact_id", "created_at"], name: "index_survey_invitations_on_contact"
    t.index ["account_id"], name: "index_survey_invitations_on_account_id"
    t.index ["contact_id"], name: "index_survey_invitations_on_contact_id"
    t.index ["source_type", "source_id", "survey_id"], name: "index_survey_invitations_on_source"
    t.index ["status", "send_at"], name: "index_survey_invitations_on_status_and_send_at"
    t.index ["survey_id"], name: "index_survey_invitations_on_survey_id"
    t.index ["survey_trigger_id"], name: "index_survey_invitations_on_survey_trigger_id"
    t.index ["token"], name: "index_survey_invitations_on_token", unique: true
  end

  create_table "survey_responses", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "survey_id"
    t.bigint "survey_invitation_id"
    t.bigint "contact_id"
    t.bigint "organization_id"
    t.bigint "case_ticket_id"
    t.bigint "evaluated_user_id"
    t.string "source_type"
    t.bigint "source_id"
    t.string "channel", null: false
    t.jsonb "answers", default: {}, null: false
    t.integer "nps"
    t.decimal "csat", precision: 3, scale: 1
    t.integer "ces"
    t.string "band"
    t.boolean "low", default: false, null: false
    t.text "comment"
    t.string "sentiment"
    t.jsonb "themes", default: [], null: false
    t.bigint "recovery_case_id"
    t.string "legacy_key"
    t.bigint "created_by_id"
    t.datetime "answered_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "answered_at"], name: "index_survey_responses_on_account_id_and_answered_at"
    t.index ["account_id", "contact_id", "answered_at"], name: "index_survey_responses_on_contact"
    t.index ["account_id", "evaluated_user_id"], name: "index_survey_responses_on_evaluated"
    t.index ["account_id", "organization_id"], name: "index_survey_responses_on_organization"
    t.index ["account_id"], name: "index_survey_responses_on_account_id"
    t.index ["contact_id"], name: "index_survey_responses_on_contact_id"
    t.index ["created_by_id"], name: "index_survey_responses_on_created_by_id"
    t.index ["legacy_key"], name: "index_survey_responses_on_legacy_key", unique: true, where: "(legacy_key IS NOT NULL)"
    t.index ["survey_id"], name: "index_survey_responses_on_survey_id"
    t.index ["survey_invitation_id"], name: "index_survey_responses_on_survey_invitation_id"
  end

  create_table "survey_triggers", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "survey_id", null: false
    t.string "event", null: false
    t.jsonb "conditions", default: {}, null: false
    t.integer "delay_minutes", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "event", "active"], name: "index_survey_triggers_on_account_id_and_event_and_active"
    t.index ["account_id"], name: "index_survey_triggers_on_account_id"
    t.index ["survey_id"], name: "index_survey_triggers_on_survey_id"
  end

  create_table "surveys", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "description"
    t.jsonb "questions", default: [], null: false
    t.jsonb "settings", default: {}, null: false
    t.string "preset"
    t.string "public_token", null: false
    t.boolean "active", default: true, null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_surveys_on_account_id"
    t.index ["created_by_id"], name: "index_surveys_on_created_by_id"
    t.index ["public_token"], name: "index_surveys_on_public_token", unique: true
  end

  create_table "taggings", id: :serial, force: :cascade do |t|
    t.integer "tag_id"
    t.string "taggable_type"
    t.integer "taggable_id"
    t.string "tagger_type"
    t.integer "tagger_id"
    t.string "context", limit: 128
    t.datetime "created_at", precision: nil
    t.index ["context"], name: "index_taggings_on_context"
    t.index ["tag_id", "taggable_id", "taggable_type", "context", "tagger_id", "tagger_type"], name: "taggings_idx", unique: true
    t.index ["tag_id"], name: "index_taggings_on_tag_id"
    t.index ["taggable_id", "taggable_type", "context"], name: "index_taggings_on_taggable_id_and_taggable_type_and_context"
    t.index ["taggable_id", "taggable_type", "tagger_id", "context"], name: "taggings_idy"
    t.index ["taggable_id"], name: "index_taggings_on_taggable_id"
    t.index ["taggable_type"], name: "index_taggings_on_taggable_type"
    t.index ["tagger_id", "tagger_type"], name: "index_taggings_on_tagger_id_and_tagger_type"
    t.index ["tagger_id"], name: "index_taggings_on_tagger_id"
  end

  create_table "tags", id: :serial, force: :cascade do |t|
    t.string "name"
    t.integer "taggings_count", default: 0
    t.index "lower((name)::text) gin_trgm_ops", name: "tags_name_trgm_idx", using: :gin
    t.index ["name"], name: "index_tags_on_name", unique: true
  end

  create_table "task_outcomes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "label", null: false
    t.integer "position", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "purpose", default: 0, null: false
    t.index ["account_id"], name: "index_task_outcomes_on_account_id"
  end

  create_table "task_recurrences", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.bigint "assignee_id"
    t.bigint "contact_id"
    t.bigint "organization_id"
    t.bigint "case_ticket_id"
    t.string "title", null: false
    t.text "description"
    t.integer "priority", default: 1, null: false
    t.integer "estimated_minutes"
    t.string "mode", default: "fixed", null: false
    t.integer "every", default: 1, null: false
    t.string "unit", default: "week", null: false
    t.integer "weekdays", default: [], null: false, array: true
    t.string "at_time"
    t.string "time_zone"
    t.date "starts_on", null: false
    t.date "ends_on"
    t.integer "max_count"
    t.integer "generated_count", default: 0, null: false
    t.integer "missed_count", default: 0, null: false
    t.date "next_on"
    t.date "last_generated_on"
    t.string "status", default: "active", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_task_recurrences_on_account_id"
    t.index ["assignee_id"], name: "index_task_recurrences_on_assignee_id"
    t.index ["case_ticket_id"], name: "index_task_recurrences_on_case_ticket_id"
    t.index ["contact_id"], name: "index_task_recurrences_on_contact_id"
    t.index ["organization_id"], name: "index_task_recurrences_on_organization_id"
    t.index ["status", "next_on"], name: "index_task_recurrences_on_status_and_next_on"
    t.index ["user_id"], name: "index_task_recurrences_on_user_id"
  end

  create_table "task_reports", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "case_task_id"
    t.bigint "case_meeting_id"
    t.bigint "case_ticket_id"
    t.bigint "contact_id"
    t.bigint "organization_id"
    t.bigint "user_id"
    t.bigint "task_outcome_id"
    t.string "outcome_label"
    t.string "title", null: false
    t.text "content", null: false
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "case_time_entry_id"
    t.integer "minutes"
    t.boolean "progress", default: false, null: false
    t.string "billing"
    t.index ["account_id", "closed_at"], name: "index_task_reports_on_account_id_and_closed_at"
    t.index ["account_id"], name: "index_task_reports_on_account_id"
    t.index ["case_meeting_id"], name: "index_task_reports_on_case_meeting_id"
    t.index ["case_task_id"], name: "index_task_reports_on_case_task_id"
    t.index ["case_ticket_id"], name: "index_task_reports_on_case_ticket_id"
    t.index ["case_time_entry_id"], name: "index_task_reports_on_case_time_entry_id"
    t.index ["contact_id"], name: "index_task_reports_on_contact_id"
    t.index ["organization_id"], name: "index_task_reports_on_organization_id"
    t.index ["task_outcome_id"], name: "index_task_reports_on_task_outcome_id"
    t.index ["user_id"], name: "index_task_reports_on_user_id"
  end

  create_table "tax_rates", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "kind", default: 0, null: false
    t.decimal "percent", precision: 7, scale: 4, default: "0.0", null: false
    t.boolean "exempt", default: false, null: false
    t.boolean "is_default", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_tax_rates_on_account_id"
  end

  create_table "team_members", force: :cascade do |t|
    t.bigint "team_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["team_id", "user_id"], name: "index_team_members_on_team_id_and_user_id", unique: true
    t.index ["team_id"], name: "index_team_members_on_team_id"
    t.index ["user_id"], name: "index_team_members_on_user_id"
  end

  create_table "teams", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.boolean "allow_auto_assign", default: true
    t.bigint "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_teams_on_account_id"
    t.index ["name", "account_id"], name: "index_teams_on_name_and_account_id", unique: true
  end

  create_table "telegram_bots", id: :serial, force: :cascade do |t|
    t.string "name"
    t.string "auth_key"
    t.integer "account_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "tracking_agent_briefs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.bigint "tracking_template_id"
    t.bigint "tracking_assistant_session_id"
    t.string "filename", null: false
    t.text "content", null: false
    t.string "sha256", null: false
    t.string "status", default: "pending", null: false
    t.jsonb "chunks", default: [], null: false
    t.jsonb "digest", default: {}, null: false
    t.jsonb "answers", default: {}, null: false
    t.jsonb "usage", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "sha256"], name: "index_tracking_agent_briefs_on_account_id_and_sha256"
    t.index ["tracking_assistant_session_id"], name: "index_tracking_agent_briefs_on_tracking_assistant_session_id"
    t.index ["tracking_template_id"], name: "index_tracking_agent_briefs_on_tracking_template_id"
    t.index ["user_id"], name: "index_tracking_agent_briefs_on_user_id"
  end

  create_table "tracking_assistant_sessions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.bigint "tracking_template_id"
    t.string "status", default: "open", null: false
    t.jsonb "messages", default: [], null: false
    t.text "draft"
    t.jsonb "validation", default: {}, null: false
    t.jsonb "proposal", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "draft_versions", default: [], null: false
    t.text "instructions"
    t.string "name"
    t.integer "base_version"
    t.jsonb "adaptation_answers", default: {}, null: false
    t.index ["account_id", "user_id", "status", "updated_at"], name: "idx_tracking_assistant_sessions_lookup"
    t.index ["tracking_template_id"], name: "index_tracking_assistant_sessions_on_tracking_template_id"
    t.index ["user_id"], name: "index_tracking_assistant_sessions_on_user_id"
  end

  create_table "tracking_campaign_clicks", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "tracking_campaign_id", null: false
    t.bigint "contact_tracking_id", null: false
    t.bigint "contact_id", null: false
    t.string "url", limit: 2000, null: false
    t.datetime "created_at", null: false
    t.index ["account_id"], name: "index_tracking_campaign_clicks_on_account_id"
    t.index ["contact_tracking_id"], name: "index_tracking_campaign_clicks_on_contact_tracking_id"
    t.index ["tracking_campaign_id", "contact_id"], name: "index_campaign_clicks_on_campaign_and_contact"
    t.index ["tracking_campaign_id"], name: "index_tracking_campaign_clicks_on_tracking_campaign_id"
  end

  create_table "tracking_campaign_entries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "tracking_campaign_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "conversation_id"
    t.bigint "automation_rule_id"
    t.bigint "contact_tracking_id"
    t.string "source", null: false
    t.string "status", null: false
    t.string "reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_tracking_campaign_entries_on_account_id"
    t.index ["automation_rule_id"], name: "index_tracking_campaign_entries_on_automation_rule_id"
    t.index ["contact_id"], name: "index_tracking_campaign_entries_on_contact_id"
    t.index ["contact_tracking_id"], name: "index_tracking_campaign_entries_on_contact_tracking_id"
    t.index ["conversation_id"], name: "index_tracking_campaign_entries_on_conversation_id"
    t.index ["tracking_campaign_id", "contact_id"], name: "index_tracking_campaign_entries_one_enrollment", unique: true, where: "((status)::text = 'enrolled'::text)"
    t.index ["tracking_campaign_id", "status"], name: "index_tracking_campaign_entries_by_status"
    t.index ["tracking_campaign_id"], name: "index_tracking_campaign_entries_on_tracking_campaign_id"
  end

  create_table "tracking_campaigns", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.bigint "tracking_template_id"
    t.bigint "inbox_id"
    t.bigint "user_id"
    t.string "objective"
    t.datetime "scheduled_for"
    t.string "status", default: "running", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "mode", default: "batch", null: false
    t.datetime "ends_at"
    t.integer "entry_delay_minutes", default: 0, null: false
    t.boolean "respect_working_hours", default: true, null: false
    t.integer "daily_cap"
    t.jsonb "audience", default: {}, null: false
    t.string "paused_reason"
    t.datetime "paused_at"
    t.string "purpose", default: "follow_up", null: false
    t.string "email_subject"
    t.bigint "handoff_board_id"
    t.bigint "handoff_column_id"
    t.integer "handoff_due_hours"
    t.integer "handoff_escalate_hours"
    t.string "email_subject_b"
    t.string "subject_ab_winner"
    t.jsonb "scoring", default: {}, null: false
    t.boolean "stop_when_not_interested", default: true, null: false
    t.boolean "stop_when_wrong_person", default: true, null: false
    t.boolean "retry_not_now", default: true, null: false
    t.bigint "event_id"
    t.string "event_status"
    t.string "engine", default: "1", null: false
    t.jsonb "brief", default: {}, null: false
    t.jsonb "touches", default: {}, null: false
    t.bigint "test_of_id"
    t.index ["account_id", "purpose"], name: "index_tracking_campaigns_on_account_id_and_purpose"
    t.index ["account_id", "status"], name: "index_tracking_campaigns_on_account_id_and_status"
    t.index ["account_id"], name: "index_tracking_campaigns_on_account_id"
    t.index ["event_id"], name: "index_tracking_campaigns_on_event_id"
    t.index ["inbox_id"], name: "index_tracking_campaigns_on_inbox_id"
    t.index ["test_of_id"], name: "index_tracking_campaigns_on_test_of_id"
    t.index ["tracking_template_id"], name: "index_tracking_campaigns_on_tracking_template_id"
    t.index ["user_id"], name: "index_tracking_campaigns_on_user_id"
  end

  create_table "tracking_deliveries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_tracking_id", null: false
    t.bigint "tracking_campaign_id"
    t.bigint "message_id"
    t.integer "attempt_number", null: false
    t.integer "repetition", default: 0, null: false
    t.integer "retry_count", default: 0, null: false
    t.string "kind", null: false
    t.string "status", default: "sent", null: false
    t.string "source_id"
    t.string "error_code"
    t.string "error_kind"
    t.text "error_title"
    t.datetime "next_retry_at"
    t.datetime "sent_at"
    t.datetime "delivered_at"
    t.datetime "read_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_tracking_deliveries_on_account_id"
    t.index ["contact_tracking_id"], name: "index_tracking_deliveries_on_contact_tracking_id"
    t.index ["created_at"], name: "index_tracking_deliveries_on_created_at"
    t.index ["message_id"], name: "index_tracking_deliveries_on_message_id", unique: true
    t.index ["sent_at"], name: "index_tracking_deliveries_pending_confirmation", where: "((status)::text = 'sent'::text)"
    t.index ["source_id"], name: "index_tracking_deliveries_on_source_id"
    t.index ["tracking_campaign_id", "status"], name: "index_tracking_deliveries_on_tracking_campaign_id_and_status"
    t.index ["tracking_campaign_id"], name: "index_tracking_deliveries_on_tracking_campaign_id"
  end

  create_table "tracking_template_versions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "tracking_template_id", null: false
    t.bigint "user_id"
    t.integer "version", default: 1, null: false
    t.string "source", default: "manual", null: false
    t.string "note"
    t.jsonb "snapshot", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["account_id"], name: "index_tracking_template_versions_on_account_id"
    t.index ["tracking_template_id", "version"], name: "index_tracking_template_versions_on_template_and_version", unique: true
  end

  create_table "tracking_templates", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "objective", null: false
    t.text "ai_context"
    t.text "complementary_prompt"
    t.json "whatsapp_templates", default: []
    t.json "tags", default: []
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "inbox_id"
    t.bigint "user_id"
    t.integer "retry_interval_value", default: 1
    t.string "retry_interval_unit", default: "days"
    t.jsonb "keyword_actions", default: [], null: false
    t.integer "kbase_hook_id"
    t.jsonb "calendar_integration_ids", default: [], null: false
    t.integer "calendar_event_duration", default: 30
    t.string "timezone"
    t.jsonb "booking_calendar_ids", default: {}, null: false
    t.string "slots_presentation", default: "detailed", null: false
    t.text "previous_complementary_prompt"
    t.jsonb "training_structure", default: {}, null: false
    t.bigint "published_prompt_id"
    t.integer "published_prompt_version"
    t.jsonb "adaptation_answers", default: {}, null: false
    t.datetime "archived_at"
    t.text "email_signature"
    t.string "customer_display_name"
    t.jsonb "resources", default: {}, null: false
    t.string "engine", default: "1", null: false
    t.jsonb "motor2", default: {}, null: false
    t.boolean "testing", default: false, null: false
    t.string "agent_function"
    t.boolean "attending", default: false, null: false
    t.bigint "attend_inbox_ids", default: [], null: false, array: true
    t.boolean "campaign_owned", default: false, null: false
    t.index ["account_id", "campaign_owned"], name: "index_tracking_templates_on_account_id_and_campaign_owned"
    t.index ["account_id", "name"], name: "index_tracking_templates_on_account_id_and_name", unique: true
    t.index ["account_id"], name: "index_tracking_templates_on_account_id"
    t.index ["archived_at"], name: "index_tracking_templates_on_archived_at"
    t.index ["attend_inbox_ids"], name: "index_tracking_templates_on_attend_inbox_ids", using: :gin
    t.index ["inbox_id"], name: "index_tracking_templates_on_inbox_id"
    t.index ["kbase_hook_id"], name: "index_tracking_templates_on_kbase_hook_id"
    t.index ["published_prompt_id"], name: "index_tracking_templates_on_published_prompt_id"
    t.index ["user_id"], name: "index_tracking_templates_on_user_id"
  end

  create_table "tracking_test_cases", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "tracking_template_id", null: false
    t.text "message", null: false
    t.string "kind", default: "propia", null: false
    t.string "source_key"
    t.string "expected_route"
    t.text "rule"
    t.text "check_text"
    t.boolean "pinned", default: false, null: false
    t.integer "position", default: 0, null: false
    t.jsonb "last_dry", default: {}, null: false
    t.jsonb "previous_dry", default: {}, null: false
    t.jsonb "last_live", default: {}, null: false
    t.jsonb "previous_live", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "turns", default: [], null: false
    t.index ["account_id"], name: "index_tracking_test_cases_on_account_id"
    t.index ["tracking_template_id", "source_key"], name: "index_tracking_test_cases_on_template_and_source_key", unique: true, where: "(source_key IS NOT NULL)"
    t.index ["tracking_template_id"], name: "index_tracking_test_cases_on_tracking_template_id"
  end

  create_table "travel_advances", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.bigint "contact_id"
    t.decimal "amount", precision: 14, scale: 2, null: false
    t.string "currency", default: "MXN", null: false
    t.string "purpose", null: false
    t.date "starts_on", null: false
    t.date "ends_on", null: false
    t.string "status", default: "open", null: false
    t.datetime "settled_at"
    t.bigint "settled_by_id"
    t.bigint "created_by_id"
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status"], name: "index_travel_advances_on_account_id_and_status"
    t.index ["account_id"], name: "index_travel_advances_on_account_id"
    t.index ["contact_id"], name: "index_travel_advances_on_contact_id"
    t.index ["user_id"], name: "index_travel_advances_on_user_id"
  end

  create_table "travel_expenses", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.bigint "contact_id"
    t.bigint "recorded_by_id"
    t.date "spent_on", null: false
    t.string "category", null: false
    t.decimal "amount", precision: 14, scale: 2, null: false
    t.string "currency", default: "MXN", null: false
    t.boolean "invoice", default: false, null: false
    t.bigint "customer_asset_id"
    t.bigint "organization_id"
    t.bigint "travel_advance_id"
    t.string "note"
    t.string "status", default: "pending", null: false
    t.bigint "reviewed_by_id"
    t.datetime "reviewed_at"
    t.string "reject_reason"
    t.datetime "reimbursed_at"
    t.bigint "reimbursed_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status", "spent_on"], name: "index_travel_expenses_on_account_id_and_status_and_spent_on"
    t.index ["account_id"], name: "index_travel_expenses_on_account_id"
    t.index ["contact_id"], name: "index_travel_expenses_on_contact_id"
    t.index ["travel_advance_id"], name: "index_travel_expenses_on_travel_advance_id"
    t.index ["user_id"], name: "index_travel_expenses_on_user_id"
  end

  create_table "unit_types", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "plural"
    t.string "identifier_label", default: "Clave", null: false
    t.string "visit_label", default: "Visita", null: false
    t.string "location_label", default: "Ubicación", null: false
    t.jsonb "fields", default: [], null: false
    t.jsonb "aliases", default: [], null: false
    t.string "preset"
    t.integer "position", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_unit_types_on_account_id"
  end

  create_table "user_calendar_integrations", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "account_id", null: false
    t.string "google_email"
    t.jsonb "tokens", default: {}
    t.jsonb "enabled_calendar_ids", default: []
    t.boolean "alert_enabled", default: true
    t.integer "alert_minutes_before", default: 15
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "push_channel_id"
    t.string "push_resource_id"
    t.string "push_channel_token"
    t.datetime "push_expires_at"
    t.string "sync_token"
    t.index ["account_id"], name: "index_user_calendar_integrations_on_account_id"
    t.index ["push_channel_id"], name: "index_user_calendar_integrations_on_push_channel_id", unique: true
    t.index ["push_expires_at"], name: "index_user_calendar_integrations_on_push_expires_at"
    t.index ["user_id", "account_id"], name: "index_user_calendar_integrations_on_user_id_and_account_id", unique: true
    t.index ["user_id"], name: "index_user_calendar_integrations_on_user_id"
  end

  create_table "users", id: :serial, force: :cascade do |t|
    t.string "provider", default: "email", null: false
    t.string "uid", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at", precision: nil
    t.datetime "remember_created_at", precision: nil
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at", precision: nil
    t.datetime "last_sign_in_at", precision: nil
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.string "confirmation_token"
    t.datetime "confirmed_at", precision: nil
    t.datetime "confirmation_sent_at", precision: nil
    t.string "unconfirmed_email"
    t.string "name", null: false
    t.string "display_name"
    t.string "email"
    t.json "tokens"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "pubsub_token"
    t.integer "availability", default: 0
    t.jsonb "ui_settings", default: {}
    t.jsonb "custom_attributes", default: {}
    t.string "type"
    t.text "message_signature"
    t.index ["email"], name: "index_users_on_email"
    t.index ["pubsub_token"], name: "index_users_on_pubsub_token", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["uid", "provider"], name: "index_users_on_uid_and_provider", unique: true
  end

  create_table "webhooks", force: :cascade do |t|
    t.integer "account_id"
    t.integer "inbox_id"
    t.string "url"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "webhook_type", default: 0
    t.jsonb "subscriptions", default: ["conversation_status_changed", "conversation_updated", "conversation_created", "contact_created", "contact_updated", "message_created", "message_updated", "webwidget_triggered"]
    t.index ["account_id", "url"], name: "index_webhooks_on_account_id_and_url", unique: true
  end

  create_table "whatsapp_account_notices", force: :cascade do |t|
    t.string "waba_id", null: false
    t.string "field", null: false
    t.string "event"
    t.string "phone_number"
    t.jsonb "details", default: {}, null: false
    t.datetime "occurred_at", null: false
    t.datetime "created_at", null: false
    t.index ["waba_id", "occurred_at"], name: "index_whatsapp_account_notices_on_waba_id_and_occurred_at"
  end

  create_table "whatsapp_templates", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "channel_whatsapp_id", null: false
    t.string "name", null: false
    t.string "category"
    t.string "language", null: false
    t.string "header_type"
    t.text "header_content"
    t.string "header_media_url"
    t.string "header_handle"
    t.text "body_text"
    t.string "footer_text"
    t.jsonb "buttons", default: [], null: false
    t.jsonb "sample_values", default: {}, null: false
    t.string "status", default: "DRAFT", null: false
    t.string "meta_template_id"
    t.string "rejection_reason"
    t.string "quality_score"
    t.text "submission_error"
    t.datetime "last_submitted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "created_by_id"
    t.index ["account_id"], name: "index_whatsapp_templates_on_account_id"
    t.index ["channel_whatsapp_id", "name", "language"], name: "index_whatsapp_templates_on_channel_name_language", unique: true
    t.index ["created_by_id"], name: "index_whatsapp_templates_on_created_by_id"
    t.index ["meta_template_id"], name: "index_whatsapp_templates_on_meta_template_id"
  end

  create_table "working_hours", force: :cascade do |t|
    t.bigint "inbox_id"
    t.bigint "account_id"
    t.integer "day_of_week", null: false
    t.boolean "closed_all_day", default: false
    t.integer "open_hour"
    t.integer "open_minutes"
    t.integer "close_hour"
    t.integer "close_minutes"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "open_all_day", default: false
    t.index ["account_id"], name: "index_working_hours_on_account_id"
    t.index ["inbox_id"], name: "index_working_hours_on_inbox_id"
  end

  add_foreign_key "access_roles", "accounts"
  add_foreign_key "account_blueprints", "accounts", on_delete: :cascade
  add_foreign_key "account_blueprints", "users", on_delete: :nullify
  add_foreign_key "account_users", "access_roles", on_delete: :nullify
  add_foreign_key "account_users", "contacts", column: "agent_contact_id"
  add_foreign_key "account_users", "crm_lookups", column: "price_list_id", on_delete: :nullify
  add_foreign_key "accounts", "accounts", column: "parent_account_id", on_delete: :nullify
  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "agent_demo_chats", "accounts", on_delete: :cascade
  add_foreign_key "agent_demo_chats", "agent_demo_links", on_delete: :cascade
  add_foreign_key "agent_demo_chats", "contacts", on_delete: :nullify
  add_foreign_key "agent_demo_chats", "conversations", on_delete: :nullify
  add_foreign_key "agent_demo_links", "accounts", on_delete: :cascade
  add_foreign_key "agent_demo_links", "tracking_templates", on_delete: :cascade
  add_foreign_key "agent_demo_links", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "agent_test_batches", "accounts"
  add_foreign_key "agent_test_batches", "tracking_templates"
  add_foreign_key "agent_test_batches", "users", column: "created_by_id"
  add_foreign_key "agent_test_cases", "accounts"
  add_foreign_key "agent_test_cases", "agent_test_batches"
  add_foreign_key "agent_test_logs", "accounts"
  add_foreign_key "agent_test_logs", "tracking_templates"
  add_foreign_key "agent_test_logs", "users"
  add_foreign_key "agent_test_runs", "accounts"
  add_foreign_key "agent_test_runs", "agent_test_batches"
  add_foreign_key "agent_test_runs", "tracking_templates"
  add_foreign_key "agent_test_runs", "users", column: "created_by_id"
  add_foreign_key "ai_agent_attachments", "accounts"
  add_foreign_key "ai_agent_attachments", "tracking_campaigns", on_delete: :cascade
  add_foreign_key "ai_agent_attachments", "tracking_templates"
  add_foreign_key "ai_follow_up_presets", "accounts"
  add_foreign_key "ai_follow_up_presets", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "ai_follow_ups", "accounts"
  add_foreign_key "ai_follow_ups", "case_tickets"
  add_foreign_key "ai_follow_ups", "contacts"
  add_foreign_key "ai_follow_ups", "conversations"
  add_foreign_key "ai_follow_ups", "users", column: "created_by_id"
  add_foreign_key "ai_usage_daily", "accounts", on_delete: :cascade
  add_foreign_key "appointment_type_hosts", "appointment_types", on_delete: :cascade
  add_foreign_key "appointment_type_hosts", "users", on_delete: :cascade
  add_foreign_key "appointment_types", "accounts", on_delete: :cascade
  add_foreign_key "assistant_guide_gaps", "accounts", on_delete: :cascade
  add_foreign_key "assistant_guide_gaps", "users", on_delete: :nullify
  add_foreign_key "assistant_threads", "accounts", on_delete: :cascade
  add_foreign_key "assistant_threads", "users", on_delete: :cascade
  add_foreign_key "bi_dashboards", "accounts", on_delete: :cascade
  add_foreign_key "bi_dashboards", "users", on_delete: :nullify
  add_foreign_key "bi_indicator_checks", "accounts", on_delete: :cascade
  add_foreign_key "bi_indicator_checks", "bi_indicators", on_delete: :cascade
  add_foreign_key "bi_indicators", "accounts", on_delete: :cascade
  add_foreign_key "bi_indicators", "bi_dashboards", on_delete: :cascade
  add_foreign_key "bi_interventions", "accounts", on_delete: :cascade
  add_foreign_key "bi_interventions", "bi_indicators", on_delete: :cascade
  add_foreign_key "bi_interventions", "users", column: "decided_by_id", on_delete: :nullify
  add_foreign_key "bi_requests", "accounts", on_delete: :cascade
  add_foreign_key "bi_requests", "users", on_delete: :nullify
  add_foreign_key "bi_snapshots", "accounts", on_delete: :cascade
  add_foreign_key "booking_resources", "accounts", on_delete: :cascade
  add_foreign_key "booking_schedules", "accounts", on_delete: :cascade
  add_foreign_key "booking_schedules", "users", on_delete: :cascade
  add_foreign_key "booking_waitlist_entries", "accounts", on_delete: :cascade
  add_foreign_key "booking_waitlist_entries", "appointment_types", on_delete: :cascade
  add_foreign_key "booking_waitlist_entries", "contacts", on_delete: :cascade
  add_foreign_key "canned_response_audits", "accounts"
  add_foreign_key "canned_response_findings", "accounts"
  add_foreign_key "canned_response_findings", "canned_responses", column: "other_canned_response_id", on_delete: :cascade
  add_foreign_key "canned_response_findings", "canned_responses", on_delete: :cascade
  add_foreign_key "canned_response_fixes", "accounts"
  add_foreign_key "canned_response_fixes", "canned_response_findings", column: "finding_id", on_delete: :nullify
  add_foreign_key "canned_response_fixes", "canned_responses", on_delete: :nullify
  add_foreign_key "canned_response_fixes", "users", on_delete: :nullify
  add_foreign_key "case_ai_configs", "accounts"
  add_foreign_key "case_categories", "case_types"
  add_foreign_key "case_events", "case_tasks", on_delete: :nullify
  add_foreign_key "case_meeting_participants", "accounts"
  add_foreign_key "case_meeting_participants", "case_meetings", on_delete: :cascade
  add_foreign_key "case_meeting_participants", "users", on_delete: :cascade
  add_foreign_key "case_meeting_series", "accounts"
  add_foreign_key "case_meeting_series", "case_tasks", on_delete: :nullify
  add_foreign_key "case_meeting_series", "case_tickets"
  add_foreign_key "case_meeting_series", "users", column: "cancelled_by_id", on_delete: :nullify
  add_foreign_key "case_meeting_series", "users", column: "organizer_id", on_delete: :nullify
  add_foreign_key "case_meetings", "accounts"
  add_foreign_key "case_meetings", "case_meeting_series", on_delete: :cascade
  add_foreign_key "case_meetings", "case_tasks", on_delete: :nullify
  add_foreign_key "case_meetings", "case_tickets"
  add_foreign_key "case_meetings", "contacts", on_delete: :cascade
  add_foreign_key "case_meetings", "organizations", on_delete: :nullify
  add_foreign_key "case_meetings", "task_recurrences", on_delete: :nullify
  add_foreign_key "case_meetings", "users", column: "cancelled_by_id", on_delete: :nullify
  add_foreign_key "case_meetings", "users", column: "held_by_id", on_delete: :nullify
  add_foreign_key "case_meetings", "users", column: "organizer_id", on_delete: :nullify
  add_foreign_key "case_outcome_reasons", "accounts"
  add_foreign_key "case_portals", "accounts"
  add_foreign_key "case_portals", "inboxes"
  add_foreign_key "case_services", "case_types"
  add_foreign_key "case_settings", "accounts"
  add_foreign_key "case_task_client_entries", "accounts", on_delete: :cascade
  add_foreign_key "case_task_client_entries", "case_tasks", on_delete: :cascade
  add_foreign_key "case_task_client_entries", "case_tickets", on_delete: :cascade
  add_foreign_key "case_task_client_entries", "contacts", on_delete: :nullify
  add_foreign_key "case_task_client_entries", "users", on_delete: :nullify
  add_foreign_key "case_tasks", "accounts"
  add_foreign_key "case_tasks", "case_tickets"
  add_foreign_key "case_tasks", "case_type_column_tasks", on_delete: :nullify
  add_foreign_key "case_tasks", "case_type_columns", column: "documentation_for_column_id", on_delete: :nullify
  add_foreign_key "case_tasks", "case_type_columns", on_delete: :nullify
  add_foreign_key "case_tasks", "contacts", on_delete: :cascade
  add_foreign_key "case_tasks", "organizations", on_delete: :nullify
  add_foreign_key "case_tasks", "task_recurrences", on_delete: :nullify
  add_foreign_key "case_tasks", "users", column: "assignee_id", on_delete: :nullify
  add_foreign_key "case_tasks", "users", column: "completed_by_id", on_delete: :nullify
  add_foreign_key "case_tasks", "users", column: "requester_id", on_delete: :nullify
  add_foreign_key "case_ticket_conversations", "accounts", on_delete: :cascade
  add_foreign_key "case_ticket_conversations", "case_tickets", on_delete: :cascade
  add_foreign_key "case_ticket_conversations", "conversations", on_delete: :cascade
  add_foreign_key "case_ticket_conversations", "users", column: "linked_by_id", on_delete: :nullify
  add_foreign_key "case_tickets", "case_outcome_reasons", column: "outcome_reason_id", on_delete: :nullify
  add_foreign_key "case_tickets", "case_outcome_reasons", column: "postpone_reason_id", on_delete: :nullify
  add_foreign_key "case_tickets", "case_type_columns", on_delete: :nullify
  add_foreign_key "case_tickets", "contact_trackings", on_delete: :nullify
  add_foreign_key "case_tickets", "contacts", on_delete: :nullify
  add_foreign_key "case_tickets", "conversations", on_delete: :nullify
  add_foreign_key "case_tickets", "customer_assets", on_delete: :nullify
  add_foreign_key "case_tickets", "maintenance_plans", on_delete: :nullify
  add_foreign_key "case_tickets", "organizations", on_delete: :nullify
  add_foreign_key "case_tickets", "users", column: "locked_by_id", on_delete: :nullify
  add_foreign_key "case_tickets", "users", column: "requester_id", on_delete: :nullify
  add_foreign_key "case_time_entries", "accounts"
  add_foreign_key "case_time_entries", "case_tickets", on_delete: :cascade
  add_foreign_key "case_time_entries", "task_reports", on_delete: :nullify
  add_foreign_key "case_time_entries", "users", on_delete: :nullify
  add_foreign_key "case_type_column_tasks", "accounts"
  add_foreign_key "case_type_column_tasks", "case_type_columns", on_delete: :cascade
  add_foreign_key "case_type_columns", "accounts"
  add_foreign_key "case_type_columns", "case_types", on_delete: :cascade
  add_foreign_key "case_type_fields", "accounts"
  add_foreign_key "case_type_fields", "case_types"
  add_foreign_key "case_work_logs", "accounts"
  add_foreign_key "case_work_logs", "case_tickets", on_delete: :cascade
  add_foreign_key "case_work_logs", "users", on_delete: :nullify
  add_foreign_key "case_work_order_items", "accounts"
  add_foreign_key "case_work_order_items", "case_tickets", on_delete: :cascade
  add_foreign_key "case_work_order_items", "catalog_items", on_delete: :nullify
  add_foreign_key "catalog_categories", "accounts"
  add_foreign_key "catalog_categories", "catalog_categories", column: "parent_id"
  add_foreign_key "catalog_item_components", "accounts"
  add_foreign_key "catalog_item_components", "catalog_items", column: "component_id", on_delete: :cascade
  add_foreign_key "catalog_item_components", "catalog_items", column: "kit_id", on_delete: :cascade
  add_foreign_key "catalog_item_prices", "accounts"
  add_foreign_key "catalog_item_prices", "catalog_items", on_delete: :cascade
  add_foreign_key "catalog_item_prices", "crm_currencies", column: "currency_id", on_delete: :nullify
  add_foreign_key "catalog_item_prices", "crm_lookups", column: "price_list_id", on_delete: :cascade
  add_foreign_key "catalog_items", "accounts"
  add_foreign_key "catalog_items", "catalog_categories"
  add_foreign_key "catalog_items", "catalog_units"
  add_foreign_key "catalog_items", "crm_characteristics", column: "characteristic1_id", on_delete: :nullify
  add_foreign_key "catalog_items", "crm_characteristics", column: "characteristic2_id", on_delete: :nullify
  add_foreign_key "catalog_items", "crm_characteristics", column: "characteristic3_id", on_delete: :nullify
  add_foreign_key "catalog_items", "crm_currencies", column: "currency_id", on_delete: :nullify
  add_foreign_key "catalog_items", "tax_rates"
  add_foreign_key "catalog_items", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "catalog_items", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "catalog_units", "accounts"
  add_foreign_key "channel_tests", "accounts", on_delete: :cascade
  add_foreign_key "channel_tests", "inboxes", on_delete: :cascade
  add_foreign_key "channel_tests", "users", on_delete: :cascade
  add_foreign_key "client_files", "accounts"
  add_foreign_key "client_files", "active_storage_attachments", column: "storage_attachment_id", on_delete: :cascade
  add_foreign_key "client_files", "active_storage_blobs", column: "blob_id", on_delete: :cascade
  add_foreign_key "client_files", "case_tickets", on_delete: :nullify
  add_foreign_key "client_files", "contacts", column: "sender_contact_id", on_delete: :nullify
  add_foreign_key "client_files", "contacts", on_delete: :nullify
  add_foreign_key "client_files", "conversations", on_delete: :nullify
  add_foreign_key "client_files", "crm_lookups", column: "category_id", on_delete: :nullify
  add_foreign_key "client_files", "organizations", on_delete: :nullify
  add_foreign_key "client_files", "users", on_delete: :nullify
  add_foreign_key "client_obligations", "accounts", on_delete: :cascade
  add_foreign_key "client_obligations", "obligation_assignments", on_delete: :cascade
  add_foreign_key "client_payments", "accounts", on_delete: :cascade
  add_foreign_key "client_portal_links", "accounts", on_delete: :cascade
  add_foreign_key "client_portal_links", "contacts", on_delete: :cascade
  add_foreign_key "client_portal_links", "organizations", on_delete: :cascade
  add_foreign_key "command_sessions", "accounts"
  add_foreign_key "command_sessions", "contacts"
  add_foreign_key "command_sessions", "conversations"
  add_foreign_key "command_sessions", "inboxes"
  add_foreign_key "command_sessions", "users", on_delete: :cascade
  add_foreign_key "contact_organizations", "accounts", on_delete: :cascade
  add_foreign_key "contact_organizations", "contacts", on_delete: :cascade
  add_foreign_key "contact_organizations", "organizations", on_delete: :cascade
  add_foreign_key "contact_trackings", "accounts"
  add_foreign_key "contact_trackings", "contacts"
  add_foreign_key "contact_trackings", "contracts", on_delete: :nullify
  add_foreign_key "contact_trackings", "conversations"
  add_foreign_key "contact_trackings", "inboxes"
  add_foreign_key "contact_trackings", "tracking_campaigns"
  add_foreign_key "contacts", "organizations", on_delete: :nullify
  add_foreign_key "contacts", "users", column: "owner_id", on_delete: :nullify
  add_foreign_key "contract_types", "accounts"
  add_foreign_key "contracts", "accounts"
  add_foreign_key "contracts", "catalog_items", on_delete: :nullify
  add_foreign_key "contracts", "contacts", on_delete: :nullify
  add_foreign_key "contracts", "contract_types"
  add_foreign_key "contracts", "customer_assets", on_delete: :nullify
  add_foreign_key "contracts", "organizations", on_delete: :nullify
  add_foreign_key "contracts", "users", column: "assignee_id", on_delete: :nullify
  add_foreign_key "conversations", "kanban_processes"
  add_foreign_key "conversations", "kanban_type_processes"
  add_foreign_key "crm_article_components", "accounts"
  add_foreign_key "crm_article_components", "crm_articles", column: "article_id", on_delete: :cascade
  add_foreign_key "crm_article_components", "crm_articles", column: "component_id"
  add_foreign_key "crm_article_lines", "accounts"
  add_foreign_key "crm_article_lines", "crm_lookups", column: "group_id", on_delete: :nullify
  add_foreign_key "crm_article_prices", "accounts"
  add_foreign_key "crm_article_prices", "crm_articles", column: "article_id", on_delete: :cascade
  add_foreign_key "crm_article_prices", "crm_currencies", column: "currency_id", on_delete: :nullify
  add_foreign_key "crm_article_prices", "crm_lookups", column: "price_list_id", on_delete: :cascade
  add_foreign_key "crm_article_taxes", "accounts"
  add_foreign_key "crm_article_taxes", "crm_articles", column: "article_id", on_delete: :cascade
  add_foreign_key "crm_article_taxes", "crm_taxes", column: "tax_id", on_delete: :cascade
  add_foreign_key "crm_articles", "accounts"
  add_foreign_key "crm_articles", "crm_article_lines", column: "line_id", on_delete: :nullify
  add_foreign_key "crm_articles", "crm_characteristics", column: "characteristic1_id"
  add_foreign_key "crm_articles", "crm_characteristics", column: "characteristic2_id"
  add_foreign_key "crm_articles", "crm_characteristics", column: "characteristic3_id"
  add_foreign_key "crm_articles", "crm_units", column: "unit_id", on_delete: :nullify
  add_foreign_key "crm_articles", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "crm_articles", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "crm_characteristic_values", "crm_characteristics", column: "characteristic_id", on_delete: :cascade
  add_foreign_key "crm_characteristics", "accounts"
  add_foreign_key "crm_cities", "accounts"
  add_foreign_key "crm_cities", "crm_states", column: "state_id", on_delete: :cascade
  add_foreign_key "crm_countries", "accounts"
  add_foreign_key "crm_currencies", "accounts"
  add_foreign_key "crm_lookups", "accounts"
  add_foreign_key "crm_organization_addresses", "accounts"
  add_foreign_key "crm_organization_addresses", "crm_cities", column: "city_id", on_delete: :nullify
  add_foreign_key "crm_organization_addresses", "organizations", on_delete: :cascade
  add_foreign_key "crm_organization_contacts", "accounts"
  add_foreign_key "crm_organization_contacts", "contacts", on_delete: :cascade
  add_foreign_key "crm_organization_contacts", "crm_organizations", column: "organization_id", on_delete: :cascade
  add_foreign_key "crm_organizations", "accounts"
  add_foreign_key "crm_organizations", "crm_currencies", column: "currency_id", on_delete: :nullify
  add_foreign_key "crm_organizations", "crm_lookups", column: "collector_id", on_delete: :nullify
  add_foreign_key "crm_organizations", "crm_lookups", column: "customer_type_id", on_delete: :nullify
  add_foreign_key "crm_organizations", "crm_lookups", column: "industry_id", on_delete: :nullify
  add_foreign_key "crm_organizations", "crm_lookups", column: "origin_id", on_delete: :nullify
  add_foreign_key "crm_organizations", "crm_lookups", column: "rating_id", on_delete: :nullify
  add_foreign_key "crm_organizations", "crm_lookups", column: "zone_id", on_delete: :nullify
  add_foreign_key "crm_organizations", "crm_payment_terms", column: "payment_term_id", on_delete: :nullify
  add_foreign_key "crm_organizations", "crm_sellers", column: "seller_id", on_delete: :nullify
  add_foreign_key "crm_organizations", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "crm_organizations", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "crm_payment_term_installments", "accounts"
  add_foreign_key "crm_payment_term_installments", "crm_payment_terms", column: "payment_term_id", on_delete: :cascade
  add_foreign_key "crm_payment_terms", "accounts"
  add_foreign_key "crm_quote_item_taxes", "accounts"
  add_foreign_key "crm_quote_item_taxes", "crm_quote_items", column: "item_id", on_delete: :cascade
  add_foreign_key "crm_quote_item_taxes", "crm_taxes", column: "tax_id", on_delete: :nullify
  add_foreign_key "crm_quote_items", "accounts"
  add_foreign_key "crm_quote_items", "crm_articles", column: "article_id", on_delete: :nullify
  add_foreign_key "crm_quote_items", "crm_lookups", column: "price_list_id", on_delete: :nullify
  add_foreign_key "crm_quote_items", "crm_quote_items", column: "parent_item_id", on_delete: :cascade
  add_foreign_key "crm_quote_items", "crm_quotes", column: "quote_id", on_delete: :cascade
  add_foreign_key "crm_quote_items", "crm_warehouses", column: "warehouse_id"
  add_foreign_key "crm_quote_series", "accounts"
  add_foreign_key "crm_quote_series", "users", on_delete: :cascade
  add_foreign_key "crm_quote_taxes", "accounts"
  add_foreign_key "crm_quote_taxes", "crm_quotes", column: "quote_id", on_delete: :cascade
  add_foreign_key "crm_quote_taxes", "crm_taxes", column: "tax_id", on_delete: :nullify
  add_foreign_key "crm_quotes", "accounts"
  add_foreign_key "crm_quotes", "contacts", on_delete: :nullify
  add_foreign_key "crm_quotes", "crm_currencies", column: "currency_id", on_delete: :nullify
  add_foreign_key "crm_quotes", "crm_organization_addresses", column: "shipping_address_id", on_delete: :nullify
  add_foreign_key "crm_quotes", "crm_organizations", column: "organization_id"
  add_foreign_key "crm_quotes", "crm_payment_terms", column: "payment_term_id", on_delete: :nullify
  add_foreign_key "crm_quotes", "crm_sellers", column: "seller_id", on_delete: :nullify
  add_foreign_key "crm_quotes", "crm_warehouses", column: "warehouse_id"
  add_foreign_key "crm_quotes", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "crm_quotes", "users", column: "status_changed_by_id", on_delete: :nullify
  add_foreign_key "crm_quotes", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "crm_sellers", "accounts"
  add_foreign_key "crm_sellers", "users", on_delete: :nullify
  add_foreign_key "crm_settings", "accounts"
  add_foreign_key "crm_states", "accounts"
  add_foreign_key "crm_states", "crm_countries", column: "country_id", on_delete: :cascade
  add_foreign_key "crm_taxes", "accounts"
  add_foreign_key "crm_units", "accounts"
  add_foreign_key "crm_warehouses", "accounts"
  add_foreign_key "customer_assets", "accounts"
  add_foreign_key "customer_assets", "contacts", on_delete: :nullify
  add_foreign_key "customer_assets", "equipment_types", on_delete: :nullify
  add_foreign_key "customer_assets", "organizations", on_delete: :nullify
  add_foreign_key "delivery_runs", "accounts", on_delete: :cascade
  add_foreign_key "delivery_stops", "accounts", on_delete: :cascade
  add_foreign_key "delivery_stops", "delivery_runs", on_delete: :cascade
  add_foreign_key "demo_imports", "accounts", on_delete: :cascade
  add_foreign_key "demo_imports", "users", on_delete: :nullify
  add_foreign_key "document_requests", "accounts", on_delete: :cascade
  add_foreign_key "drive_connections", "accounts"
  add_foreign_key "drive_connections", "users", on_delete: :nullify
  add_foreign_key "email_signatures", "accounts", on_delete: :cascade
  add_foreign_key "email_signatures", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "email_suppressions", "accounts"
  add_foreign_key "equipment_readings", "accounts", on_delete: :cascade
  add_foreign_key "equipment_readings", "case_tickets", on_delete: :nullify
  add_foreign_key "equipment_readings", "customer_assets", on_delete: :cascade
  add_foreign_key "equipment_readings", "users", on_delete: :nullify
  add_foreign_key "equipment_receptions", "accounts", on_delete: :cascade
  add_foreign_key "equipment_receptions", "case_tickets", on_delete: :cascade
  add_foreign_key "equipment_receptions", "customer_assets", on_delete: :nullify
  add_foreign_key "equipment_receptions", "users", on_delete: :nullify
  add_foreign_key "equipment_types", "accounts", on_delete: :cascade
  add_foreign_key "event_attendees", "accounts"
  add_foreign_key "event_attendees", "contacts", on_delete: :cascade
  add_foreign_key "event_attendees", "events", on_delete: :cascade
  add_foreign_key "event_attendees", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "event_capture_links", "accounts", on_delete: :cascade
  add_foreign_key "event_capture_links", "events", on_delete: :cascade
  add_foreign_key "event_capture_links", "inboxes", on_delete: :cascade
  add_foreign_key "event_capture_links", "users", on_delete: :nullify
  add_foreign_key "events", "accounts"
  add_foreign_key "events", "users", column: "owner_id", on_delete: :nullify
  add_foreign_key "general_conditions", "accounts"
  add_foreign_key "inboxes", "portals"
  add_foreign_key "inventory_units", "accounts", on_delete: :cascade
  add_foreign_key "inventory_units", "contacts", column: "owner_contact_id", on_delete: :nullify
  add_foreign_key "inventory_units", "unit_types", on_delete: :restrict
  add_foreign_key "inventory_units", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "kanban_processes", "accounts"
  add_foreign_key "kanban_processes", "kanban_type_processes"
  add_foreign_key "kanban_type_processes", "accounts"
  add_foreign_key "knowledge_items", "accounts"
  add_foreign_key "knowledge_items", "knowledge_sources"
  add_foreign_key "knowledge_sources", "accounts"
  add_foreign_key "license_plan_events", "license_plans", on_delete: :cascade
  add_foreign_key "license_plans", "license_plans", column: "next_plan_id", on_delete: :nullify
  add_foreign_key "maintenance_plans", "accounts"
  add_foreign_key "maintenance_plans", "case_types"
  add_foreign_key "maintenance_plans", "contacts", on_delete: :cascade
  add_foreign_key "maintenance_plans", "customer_assets", on_delete: :nullify
  add_foreign_key "maintenance_plans", "organizations", on_delete: :nullify
  add_foreign_key "maintenance_plans", "users", column: "assignee_id", on_delete: :nullify
  add_foreign_key "motor2_reports", "accounts"
  add_foreign_key "motor2_reports", "tracking_templates"
  add_foreign_key "motor2_reports", "users"
  add_foreign_key "motor2_tests", "accounts"
  add_foreign_key "motor2_tests", "tracking_templates"
  add_foreign_key "motor2_versions", "accounts"
  add_foreign_key "motor2_versions", "tracking_templates"
  add_foreign_key "motor2_versions", "users"
  add_foreign_key "obligation_assignments", "accounts", on_delete: :cascade
  add_foreign_key "obligation_assignments", "obligation_types", on_delete: :cascade
  add_foreign_key "obligation_types", "accounts", on_delete: :cascade
  add_foreign_key "organization_events", "organizations", on_delete: :cascade
  add_foreign_key "organization_events", "users", on_delete: :nullify
  add_foreign_key "organizations", "accounts"
  add_foreign_key "organizations", "contacts", column: "primary_contact_id", on_delete: :nullify
  add_foreign_key "organizations", "crm_currencies", column: "currency_id", on_delete: :nullify
  add_foreign_key "organizations", "crm_lookups", column: "collector_id", on_delete: :nullify
  add_foreign_key "organizations", "crm_lookups", column: "customer_type_id", on_delete: :nullify
  add_foreign_key "organizations", "crm_lookups", column: "industry_id", on_delete: :nullify
  add_foreign_key "organizations", "crm_lookups", column: "origin_id", on_delete: :nullify
  add_foreign_key "organizations", "crm_lookups", column: "rating_id", on_delete: :nullify
  add_foreign_key "organizations", "crm_lookups", column: "zone_id", on_delete: :nullify
  add_foreign_key "organizations", "payment_terms", on_delete: :nullify
  add_foreign_key "organizations", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "organizations", "users", column: "owner_id", on_delete: :nullify
  add_foreign_key "organizations", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "part_orders", "accounts", on_delete: :cascade
  add_foreign_key "part_orders", "case_tickets", on_delete: :cascade
  add_foreign_key "part_orders", "catalog_items", on_delete: :nullify
  add_foreign_key "part_orders", "users", on_delete: :nullify
  add_foreign_key "payment_claims", "accounts"
  add_foreign_key "payment_claims", "receivable_customers", on_delete: :cascade
  add_foreign_key "payment_promises", "accounts"
  add_foreign_key "payment_promises", "receivable_customers", on_delete: :cascade
  add_foreign_key "payment_term_installments", "accounts"
  add_foreign_key "payment_term_installments", "payment_terms", on_delete: :cascade
  add_foreign_key "payment_terms", "accounts"
  add_foreign_key "portal_chat_messages", "accounts", column: "support_account_id", on_delete: :nullify
  add_foreign_key "portal_chat_messages", "case_tickets", on_delete: :nullify
  add_foreign_key "portal_chat_messages", "channel_tests", on_delete: :nullify
  add_foreign_key "portal_chat_messages", "support_fault_notices", on_delete: :nullify
  add_foreign_key "portal_chat_messages", "support_investigations", on_delete: :nullify
  add_foreign_key "portal_chat_messages", "support_sessions", on_delete: :nullify
  add_foreign_key "prospect_lists", "accounts"
  add_foreign_key "prospect_lists", "tracking_campaigns", on_delete: :nullify
  add_foreign_key "published_prompt_files", "published_prompts", on_delete: :cascade
  add_foreign_key "published_prompts", "accounts"
  add_foreign_key "published_prompts", "tracking_templates", on_delete: :nullify
  add_foreign_key "published_prompts", "users", on_delete: :nullify
  add_foreign_key "quote_formats", "accounts"
  add_foreign_key "quote_items", "accounts"
  add_foreign_key "quote_items", "catalog_items", on_delete: :nullify
  add_foreign_key "quote_items", "quotes", on_delete: :cascade
  add_foreign_key "quote_milestones", "accounts", on_delete: :cascade
  add_foreign_key "quote_milestones", "quotes", on_delete: :cascade
  add_foreign_key "quotes", "accounts"
  add_foreign_key "quotes", "case_outcome_reasons", column: "outcome_reason_id", on_delete: :nullify
  add_foreign_key "quotes", "case_tickets", column: "opportunity_id", on_delete: :nullify
  add_foreign_key "quotes", "case_tickets", column: "origin_ticket_id", on_delete: :nullify
  add_foreign_key "quotes", "contacts"
  add_foreign_key "quotes", "crm_lookups", column: "price_list_id", on_delete: :nullify
  add_foreign_key "quotes", "general_conditions", on_delete: :nullify
  add_foreign_key "quotes", "organizations", on_delete: :nullify
  add_foreign_key "quotes", "payment_terms", on_delete: :nullify
  add_foreign_key "quotes", "quote_formats", on_delete: :nullify
  add_foreign_key "quotes", "quotes", column: "parent_quote_id", on_delete: :nullify
  add_foreign_key "quotes", "users", column: "assignee_id", on_delete: :nullify
  add_foreign_key "ready_agent_sessions", "accounts"
  add_foreign_key "ready_agent_sessions", "case_meetings", on_delete: :nullify
  add_foreign_key "ready_agent_sessions", "contacts"
  add_foreign_key "ready_agent_sessions", "conversations"
  add_foreign_key "ready_agent_sessions", "ready_agents"
  add_foreign_key "ready_agents", "accounts"
  add_foreign_key "ready_agents", "users", column: "created_by_id"
  add_foreign_key "receivable_customers", "accounts"
  add_foreign_key "receivable_events", "accounts"
  add_foreign_key "receivable_events", "receivables", on_delete: :cascade
  add_foreign_key "receivable_imports", "accounts"
  add_foreign_key "receivables", "accounts"
  add_foreign_key "receivables", "receivable_customers", on_delete: :cascade
  add_foreign_key "route_visits", "accounts", on_delete: :cascade
  add_foreign_key "sales_budget_lines", "accounts", on_delete: :cascade
  add_foreign_key "sales_budget_lines", "catalog_items", on_delete: :cascade
  add_foreign_key "sales_budget_lines", "contacts", on_delete: :cascade
  add_foreign_key "sales_budget_lines", "organizations", on_delete: :cascade
  add_foreign_key "sales_budget_lines", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "sales_budget_lines", "users", on_delete: :cascade
  add_foreign_key "sales_route_stops", "accounts", on_delete: :cascade
  add_foreign_key "sales_route_stops", "sales_routes", on_delete: :cascade
  add_foreign_key "sales_routes", "accounts", on_delete: :cascade
  add_foreign_key "scheduled_messages", "accounts"
  add_foreign_key "scheduled_messages", "conversations"
  add_foreign_key "scheduled_messages", "users", on_delete: :cascade
  add_foreign_key "support_channel_inboxes", "inboxes", on_delete: :cascade
  add_foreign_key "support_channel_inboxes", "users", column: "changed_by_id", on_delete: :nullify
  add_foreign_key "support_channel_links", "contact_inboxes", on_delete: :cascade
  add_foreign_key "support_channel_links", "users", on_delete: :cascade
  add_foreign_key "support_error_events", "accounts", on_delete: :cascade
  add_foreign_key "support_error_events", "users", on_delete: :cascade
  add_foreign_key "support_fault_notices", "accounts", on_delete: :cascade
  add_foreign_key "support_fault_notices", "case_tickets", on_delete: :cascade
  add_foreign_key "support_fault_notices", "portal_chats", on_delete: :nullify
  add_foreign_key "support_fault_notices", "support_sessions", on_delete: :nullify
  add_foreign_key "support_fault_notices", "users", on_delete: :cascade
  add_foreign_key "support_internal_errors", "accounts", on_delete: :cascade
  add_foreign_key "support_investigations", "support_sessions", on_delete: :cascade
  add_foreign_key "support_sessions", "accounts", on_delete: :cascade
  add_foreign_key "support_sessions", "case_tickets", on_delete: :nullify
  add_foreign_key "support_sessions", "support_solutions", column: "solution_id", on_delete: :nullify
  add_foreign_key "support_sessions", "users", on_delete: :nullify
  add_foreign_key "support_solutions", "users", column: "reviewed_by_id", on_delete: :nullify
  add_foreign_key "survey_invitations", "accounts", on_delete: :cascade
  add_foreign_key "survey_invitations", "contacts", on_delete: :cascade
  add_foreign_key "survey_invitations", "survey_triggers", on_delete: :nullify
  add_foreign_key "survey_invitations", "surveys", on_delete: :cascade
  add_foreign_key "survey_responses", "accounts", on_delete: :cascade
  add_foreign_key "survey_responses", "contacts", on_delete: :nullify
  add_foreign_key "survey_responses", "survey_invitations", on_delete: :nullify
  add_foreign_key "survey_responses", "surveys", on_delete: :nullify
  add_foreign_key "survey_responses", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "survey_triggers", "accounts", on_delete: :cascade
  add_foreign_key "survey_triggers", "surveys", on_delete: :cascade
  add_foreign_key "surveys", "accounts", on_delete: :cascade
  add_foreign_key "surveys", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "task_outcomes", "accounts"
  add_foreign_key "task_recurrences", "accounts"
  add_foreign_key "task_recurrences", "case_tickets", on_delete: :cascade
  add_foreign_key "task_recurrences", "contacts", on_delete: :nullify
  add_foreign_key "task_recurrences", "organizations", on_delete: :nullify
  add_foreign_key "task_recurrences", "users"
  add_foreign_key "task_recurrences", "users", column: "assignee_id", on_delete: :nullify
  add_foreign_key "task_reports", "accounts"
  add_foreign_key "task_reports", "case_meetings", on_delete: :nullify
  add_foreign_key "task_reports", "case_tasks", on_delete: :nullify
  add_foreign_key "task_reports", "case_tickets", on_delete: :nullify
  add_foreign_key "task_reports", "case_time_entries", on_delete: :nullify
  add_foreign_key "task_reports", "contacts", on_delete: :nullify
  add_foreign_key "task_reports", "organizations", on_delete: :nullify
  add_foreign_key "task_reports", "task_outcomes", on_delete: :nullify
  add_foreign_key "task_reports", "users", on_delete: :nullify
  add_foreign_key "tax_rates", "accounts"
  add_foreign_key "tracking_agent_briefs", "accounts"
  add_foreign_key "tracking_agent_briefs", "tracking_assistant_sessions", on_delete: :nullify
  add_foreign_key "tracking_agent_briefs", "tracking_templates", on_delete: :nullify
  add_foreign_key "tracking_agent_briefs", "users", on_delete: :cascade
  add_foreign_key "tracking_assistant_sessions", "accounts"
  add_foreign_key "tracking_assistant_sessions", "tracking_templates", on_delete: :nullify
  add_foreign_key "tracking_assistant_sessions", "users", on_delete: :cascade
  add_foreign_key "tracking_campaign_clicks", "accounts"
  add_foreign_key "tracking_campaign_clicks", "tracking_campaigns", on_delete: :cascade
  add_foreign_key "tracking_campaign_entries", "accounts", on_delete: :cascade
  add_foreign_key "tracking_campaign_entries", "automation_rules", on_delete: :nullify
  add_foreign_key "tracking_campaign_entries", "contact_trackings", on_delete: :nullify
  add_foreign_key "tracking_campaign_entries", "contacts", on_delete: :cascade
  add_foreign_key "tracking_campaign_entries", "conversations", on_delete: :nullify
  add_foreign_key "tracking_campaign_entries", "tracking_campaigns", on_delete: :cascade
  add_foreign_key "tracking_campaigns", "accounts"
  add_foreign_key "tracking_campaigns", "events", on_delete: :nullify
  add_foreign_key "tracking_campaigns", "inboxes"
  add_foreign_key "tracking_campaigns", "tracking_campaigns", column: "test_of_id", on_delete: :cascade
  add_foreign_key "tracking_campaigns", "tracking_templates"
  add_foreign_key "tracking_campaigns", "users", on_delete: :nullify
  add_foreign_key "tracking_deliveries", "accounts", on_delete: :cascade
  add_foreign_key "tracking_deliveries", "contact_trackings", on_delete: :cascade
  add_foreign_key "tracking_deliveries", "messages", on_delete: :nullify
  add_foreign_key "tracking_deliveries", "tracking_campaigns", on_delete: :nullify
  add_foreign_key "tracking_template_versions", "accounts"
  add_foreign_key "tracking_template_versions", "tracking_templates", on_delete: :cascade
  add_foreign_key "tracking_template_versions", "users", on_delete: :nullify
  add_foreign_key "tracking_templates", "accounts"
  add_foreign_key "tracking_templates", "inboxes"
  add_foreign_key "tracking_templates", "published_prompts", on_delete: :nullify
  add_foreign_key "tracking_templates", "users", on_delete: :nullify
  add_foreign_key "tracking_test_cases", "accounts"
  add_foreign_key "tracking_test_cases", "tracking_templates"
  add_foreign_key "travel_advances", "accounts", on_delete: :cascade
  add_foreign_key "travel_expenses", "accounts", on_delete: :cascade
  add_foreign_key "unit_types", "accounts", on_delete: :cascade
  add_foreign_key "user_calendar_integrations", "accounts"
  add_foreign_key "portal_chats", "accounts", column: "support_account_id", on_delete: :nullify
  add_foreign_key "portal_chats", "conversations", on_delete: :nullify
  add_foreign_key "portal_chats", "support_sessions", on_delete: :nullify
  add_foreign_key "user_calendar_integrations", "users", on_delete: :cascade
  create_trigger("accounts_after_insert_row_tr", :generated => true, :compatibility => 1).
      on("accounts").
      after(:insert).
      for_each(:row) do
    "execute format('create sequence IF NOT EXISTS conv_dpid_seq_%s', NEW.id);"
  end

  create_trigger("conversations_before_insert_row_tr", :generated => true, :compatibility => 1).
      on("conversations").
      before(:insert).
      for_each(:row) do
    "NEW.display_id := nextval('conv_dpid_seq_' || NEW.account_id);"
  end

  create_trigger("camp_dpid_before_insert", :generated => true, :compatibility => 1).
      on("accounts").
      name("camp_dpid_before_insert").
      after(:insert).
      for_each(:row) do
    "execute format('create sequence IF NOT EXISTS camp_dpid_seq_%s', NEW.id);"
  end

  create_trigger("campaigns_before_insert_row_tr", :generated => true, :compatibility => 1).
      on("campaigns").
      before(:insert).
      for_each(:row) do
    "NEW.display_id := nextval('camp_dpid_seq_' || NEW.account_id);"
  end

end
