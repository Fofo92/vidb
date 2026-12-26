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

ActiveRecord::Schema[8.1].define(version: 2026_12_26_014500) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "catalogue_episode_links", force: :cascade do |t|
    t.bigint "record_id", null: false
    t.string "provider", null: false
    t.bigint "external_series_id", null: false
    t.bigint "external_episode_id", null: false
    t.integer "local_season_number", null: false
    t.integer "local_episode_number", null: false
    t.integer "external_season_number", null: false
    t.integer "external_episode_number", null: false
    t.jsonb "evidence", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["provider", "external_episode_id"], name: "index_unique_catalogue_external_episode", unique: true
    t.index ["provider", "record_id"], name: "index_unique_catalogue_record_provider", unique: true
    t.index ["record_id"], name: "index_catalogue_episode_links_on_record_id"
  end

  create_table "catalogue_episode_partitions", force: :cascade do |t|
    t.bigint "record_id", null: false
    t.bigint "external_series_id", null: false
    t.bigint "external_episode_id", null: false
    t.integer "external_season_number", null: false
    t.integer "external_episode_number", null: false
    t.integer "part_number", null: false
    t.integer "part_count", null: false
    t.jsonb "evidence", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["external_episode_id", "part_number"], name: "index_unique_catalogue_episode_partition", unique: true
    t.index ["record_id"], name: "index_catalogue_episode_partitions_on_record_id", unique: true
    t.check_constraint "part_number > 0 AND part_count > 1 AND part_number <= part_count", name: "catalogue_episode_partition_numbers"
  end

  create_table "countries", force: :cascade do |t|
    t.string "short_name"
    t.string "long_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "flag"
  end

  create_table "countries_records", id: false, force: :cascade do |t|
    t.bigint "record_id", null: false
    t.bigint "country_id", null: false
  end

  create_table "dvd_contents", force: :cascade do |t|
    t.bigint "dvd_edition_id", null: false
    t.bigint "record_id", null: false
    t.bigint "language_version_id"
    t.string "audio_languages", default: "", null: false
    t.string "subtitle_languages", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["dvd_edition_id", "record_id"], name: "index_dvd_contents_on_dvd_edition_id_and_record_id", unique: true
    t.index ["dvd_edition_id"], name: "index_dvd_contents_on_dvd_edition_id"
    t.index ["language_version_id"], name: "index_dvd_contents_on_language_version_id"
    t.index ["record_id"], name: "index_dvd_contents_on_record_id"
  end

  create_table "dvd_editions", force: :cascade do |t|
    t.bigint "record_id", null: false
    t.string "ean", limit: 13, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ean"], name: "index_dvd_editions_on_ean", unique: true
    t.index ["record_id"], name: "index_dvd_editions_on_record_id"
  end

  create_table "dvd_preparations", force: :cascade do |t|
    t.string "ean", limit: 13, null: false
    t.string "provisional_title"
    t.integer "announced_content_count"
    t.text "notes"
    t.jsonb "external_titles", default: [], null: false
    t.string "lookup_status", default: "pending", null: false
    t.datetime "lookup_checked_at"
    t.datetime "last_scanned_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ean"], name: "index_dvd_preparations_on_ean", unique: true
    t.check_constraint "announced_content_count IS NULL OR announced_content_count > 0", name: "dvd_preparations_positive_content_count"
  end

  create_table "genders", force: :cascade do |t|
    t.string "name"
    t.text "comment"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "genders_records", id: false, force: :cascade do |t|
    t.bigint "record_id", null: false
    t.bigint "gender_id", null: false
  end

  create_table "language_versions", force: :cascade do |t|
    t.string "long_name"
    t.string "short_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "media", force: :cascade do |t|
    t.string "short_name"
    t.string "long_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "media_records", id: false, force: :cascade do |t|
    t.bigint "record_id", null: false
    t.bigint "medium_id", null: false
  end

  create_table "reconciliation_case_reviews", force: :cascade do |t|
    t.bigint "reconciliation_case_id", null: false
    t.bigint "user_id", null: false
    t.string "rule_key", null: false
    t.integer "rule_version", null: false
    t.string "case_key", null: false
    t.string "fingerprint", null: false
    t.string "decision", null: false
    t.text "comment"
    t.json "history", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["reconciliation_case_id"], name: "idx_case_reviews_case"
    t.index ["rule_key", "rule_version", "case_key"], name: "idx_case_reviews_identity", unique: true
    t.index ["user_id"], name: "index_reconciliation_case_reviews_on_user_id"
    t.check_constraint "decision::text = ANY (ARRAY['approved'::character varying::text, 'deferred'::character varying::text, 'rejected'::character varying::text])", name: "case_reviews_decision_check"
  end

  create_table "reconciliation_cases", force: :cascade do |t|
    t.string "axis", null: false
    t.string "rule_key", null: false
    t.integer "rule_version", null: false
    t.string "case_key", null: false
    t.string "fingerprint", null: false
    t.string "status", default: "pending", null: false
    t.boolean "active", default: true, null: false
    t.json "payload", default: {}, null: false
    t.json "result", default: {}, null: false
    t.text "error"
    t.integer "attempts", default: 0, null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active", "axis", "rule_key", "status"], name: "index_reconciliation_cases_on_work"
    t.index ["rule_key", "case_key", "fingerprint"], name: "index_reconciliation_cases_on_identity", unique: true
  end

  create_table "reconciliation_record_changes", force: :cascade do |t|
    t.bigint "record_id", null: false
    t.bigint "reconciliation_case_id", null: false
    t.string "before_digest", null: false
    t.string "after_digest", null: false
    t.json "after_snapshot", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["reconciliation_case_id"], name: "index_reconciliation_record_changes_on_reconciliation_case_id"
    t.index ["record_id", "id"], name: "index_reconciliation_record_changes_on_record_id_and_id"
  end

  create_table "reconciliation_rule_decisions", force: :cascade do |t|
    t.string "rule_key", null: false
    t.integer "rule_version", null: false
    t.string "decision", null: false
    t.json "case_fingerprints", default: [], null: false
    t.text "comment"
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["rule_key", "rule_version"], name: "index_reconciliation_decisions_on_rule", unique: true
    t.index ["user_id"], name: "index_reconciliation_rule_decisions_on_user_id"
  end

  create_table "reconciliation_runs", force: :cascade do |t|
    t.string "status", default: "queued", null: false
    t.string "mode", default: "refresh", null: false
    t.string "rule_key"
    t.bigint "user_id"
    t.json "summary", default: {}, null: false
    t.text "error"
    t.boolean "stop_requested", default: false, null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["status", "created_at"], name: "index_reconciliation_runs_on_status_and_created_at"
    t.index ["user_id"], name: "index_reconciliation_runs_on_user_id"
  end

  create_table "record_posters", force: :cascade do |t|
    t.bigint "record_id", null: false
    t.jsonb "source", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["record_id"], name: "index_record_posters_on_record_id", unique: true
  end

  create_table "record_ratings", force: :cascade do |t|
    t.bigint "record_id", null: false
    t.bigint "user_id", null: false
    t.integer "value", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["record_id"], name: "index_record_ratings_on_record_id"
    t.index ["user_id", "record_id"], name: "index_record_ratings_on_user_id_and_record_id", unique: true
    t.check_constraint "value >= 1 AND value <= 5", name: "record_ratings_value_check"
  end

  create_table "records", force: :cascade do |t|
    t.string "original_title"
    t.string "french_title"
    t.integer "length_in_mn"
    t.integer "year"
    t.boolean "is_seen", default: false
    t.boolean "is_available", default: false
    t.text "abstract"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "rank"
    t.boolean "is_recorded"
    t.bigint "language_version_id"
    t.boolean "is_checked", default: false
    t.string "ancestry"
    t.bigint "country_id"
    t.string "record_kind", default: "undetermined", null: false
    t.datetime "seen_state_confirmed_at"
    t.integer "broadcast_part_count", default: 1, null: false
    t.string "year_basis", default: "unknown", null: false
    t.jsonb "year_evidence", default: {}, null: false
    t.jsonb "year_history", default: [], null: false
    t.jsonb "abstract_provenance", default: {}, null: false
    t.jsonb "genre_provenance", default: {}, null: false
    t.string "descendant_country_mode", default: "current", null: false
    t.string "descendant_genre_mode", default: "current", null: false
    t.boolean "tv_acquisition_advice_hidden", default: false, null: false
    t.boolean "ever_acquired"
    t.index ["ancestry"], name: "index_records_on_ancestry"
    t.index ["country_id"], name: "index_records_on_country_id"
    t.index ["language_version_id"], name: "index_records_on_language_version_id"
    t.check_constraint "broadcast_part_count > 0", name: "records_broadcast_part_count_check"
    t.check_constraint "record_kind::text = ANY (ARRAY['undetermined'::character varying::text, 'standalone_video'::character varying::text, 'collection'::character varying::text, 'series'::character varying::text, 'season'::character varying::text, 'episode'::character varying::text])", name: "records_record_kind_check"
    t.check_constraint "year_basis::text = ANY (ARRAY['unknown'::character varying::text, 'first_release'::character varying::text, 'production'::character varying::text])", name: "records_year_basis_check"
  end

  create_table "tv_broadcast_observations", force: :cascade do |t|
    t.bigint "guide_channel_id", null: false
    t.string "fingerprint", null: false
    t.integer "fingerprint_version", default: 1, null: false
    t.timestamptz "starts_at", null: false
    t.timestamptz "ends_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "source_start"
    t.string "source_stop"
    t.jsonb "titles", default: [], null: false
    t.jsonb "subtitles", default: [], null: false
    t.jsonb "descriptions", default: [], null: false
    t.jsonb "categories", default: [], null: false
    t.jsonb "episode_numbers", default: [], null: false
    t.index ["fingerprint_version", "fingerprint"], name: "index_unique_tv_broadcast_observation_fingerprint", unique: true
    t.index ["guide_channel_id", "starts_at", "ends_at"], name: "index_tv_broadcast_observations_on_channel_and_time"
    t.index ["guide_channel_id"], name: "index_tv_broadcast_observations_on_guide_channel_id"
    t.check_constraint "ends_at > starts_at", name: "tv_broadcast_observations_time_interval_check"
    t.check_constraint "fingerprint::text ~ '^[0-9A-Fa-f]{64}$'::text", name: "tv_broadcast_observations_fingerprint_check"
    t.check_constraint "fingerprint_version > 0", name: "tv_broadcast_observations_fingerprint_version_check"
    t.check_constraint "jsonb_typeof(categories) = 'array'::text", name: "tv_broadcast_observations_categories_array_check"
    t.check_constraint "jsonb_typeof(descriptions) = 'array'::text", name: "tv_broadcast_observations_descriptions_array_check"
    t.check_constraint "jsonb_typeof(episode_numbers) = 'array'::text", name: "tv_broadcast_observations_episode_numbers_array_check"
    t.check_constraint "jsonb_typeof(subtitles) = 'array'::text", name: "tv_broadcast_observations_subtitles_array_check"
    t.check_constraint "jsonb_typeof(titles) = 'array'::text", name: "tv_broadcast_observations_titles_array_check"
  end

  create_table "tv_channels", force: :cascade do |t|
    t.string "display_name", null: false
    t.boolean "enabled", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "logical_number"
    t.boolean "favorite", default: true, null: false
    t.string "kaffeine_name"
    t.index ["kaffeine_name"], name: "index_tv_channels_on_kaffeine_name", unique: true
    t.index ["logical_number"], name: "index_tv_channels_on_logical_number", unique: true
    t.check_constraint "logical_number > 0", name: "tv_channels_logical_number_positive_check"
  end

  create_table "tv_guide_channels", force: :cascade do |t|
    t.bigint "guide_source_id", null: false
    t.bigint "channel_id"
    t.string "external_id", null: false
    t.jsonb "display_names", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["channel_id"], name: "index_tv_guide_channels_on_channel_id"
    t.index ["guide_source_id", "external_id"], name: "index_tv_guide_channels_on_guide_source_id_and_external_id", unique: true
    t.index ["guide_source_id"], name: "index_tv_guide_channels_on_guide_source_id"
  end

  create_table "tv_guide_import_channels", force: :cascade do |t|
    t.bigint "guide_import_id", null: false
    t.bigint "guide_channel_id", null: false
    t.jsonb "display_names", default: [], null: false
    t.integer "programme_count", default: 0, null: false
    t.timestamptz "first_starts_at"
    t.timestamptz "last_ends_at"
    t.integer "gap_count", default: 0, null: false
    t.bigint "total_gap_duration_seconds", default: 0, null: false
    t.jsonb "gaps", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["guide_channel_id"], name: "index_tv_guide_import_channels_on_guide_channel_id"
    t.index ["guide_import_id", "guide_channel_id"], name: "index_unique_tv_guide_import_channel", unique: true
    t.index ["guide_import_id"], name: "index_tv_guide_import_channels_on_guide_import_id"
    t.check_constraint "gap_count = jsonb_array_length(gaps)", name: "tv_guide_import_channels_gap_count_matches_gaps_check"
    t.check_constraint "gap_count > 0 OR total_gap_duration_seconds = 0", name: "tv_guide_import_channels_empty_gap_duration_check"
    t.check_constraint "gap_count >= 0", name: "tv_guide_import_channels_gap_count_check"
    t.check_constraint "jsonb_typeof(display_names) = 'array'::text", name: "tv_guide_import_channels_display_names_array_check"
    t.check_constraint "jsonb_typeof(gaps) = 'array'::text", name: "tv_guide_import_channels_gaps_array_check"
    t.check_constraint "programme_count = 0 AND first_starts_at IS NULL AND last_ends_at IS NULL OR programme_count > 0 AND first_starts_at IS NOT NULL AND last_ends_at IS NOT NULL AND last_ends_at > first_starts_at", name: "tv_guide_import_channels_coverage_interval_check"
    t.check_constraint "programme_count >= 0", name: "tv_guide_import_channels_programme_count_check"
    t.check_constraint "total_gap_duration_seconds >= 0", name: "tv_guide_import_channels_total_gap_duration_seconds_check"
  end

  create_table "tv_guide_import_observations", force: :cascade do |t|
    t.bigint "guide_import_id", null: false
    t.bigint "broadcast_observation_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["broadcast_observation_id"], name: "index_tv_guide_import_observations_on_broadcast_observation_id"
    t.index ["guide_import_id", "broadcast_observation_id"], name: "index_unique_tv_guide_import_observation", unique: true
    t.index ["guide_import_id"], name: "index_tv_guide_import_observations_on_guide_import_id"
  end

  create_table "tv_guide_imports", force: :cascade do |t|
    t.bigint "guide_source_id", null: false
    t.string "document_sha256", null: false
    t.bigint "document_byte_size", null: false
    t.string "status", default: "running", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "started_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "finished_at"
    t.jsonb "source_metadata", default: {}, null: false
    t.integer "channel_count", default: 0, null: false
    t.integer "source_programme_count", default: 0, null: false
    t.integer "programme_count", default: 0, null: false
    t.integer "duplicate_programme_count", default: 0, null: false
    t.text "error_message"
    t.index ["guide_source_id", "document_sha256"], name: "index_unique_successful_tv_guide_import", unique: true, where: "((status)::text = 'succeeded'::text)"
    t.index ["guide_source_id"], name: "index_tv_guide_imports_on_guide_source_id"
    t.check_constraint "channel_count >= 0", name: "tv_guide_imports_channel_count_check"
    t.check_constraint "document_byte_size >= 0", name: "tv_guide_imports_byte_size_check"
    t.check_constraint "document_sha256::text ~ '^[0-9A-Fa-f]{64}$'::text", name: "tv_guide_imports_sha256_check"
    t.check_constraint "duplicate_programme_count >= 0", name: "tv_guide_imports_duplicate_programme_count_check"
    t.check_constraint "programme_count >= 0", name: "tv_guide_imports_programme_count_check"
    t.check_constraint "source_programme_count >= 0", name: "tv_guide_imports_source_programme_count_check"
    t.check_constraint "status::text = ANY (ARRAY['running'::character varying::text, 'succeeded'::character varying::text, 'failed'::character varying::text])", name: "tv_guide_imports_status_check"
  end

  create_table "tv_guide_sources", force: :cascade do |t|
    t.string "name", null: false
    t.string "display_name", null: false
    t.boolean "enabled", default: true, null: false
    t.string "time_zone", default: "Europe/Paris", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "last_verified_at"
    t.index ["name"], name: "index_tv_guide_sources_on_name", unique: true
  end

  create_table "tv_kaffeine_schedule_links", force: :cascade do |t|
    t.bigint "recording_intent_id", null: false
    t.bigint "kaffeine_key", null: false
    t.string "origin", null: false
    t.string "name", null: false
    t.string "channel", null: false
    t.timestamptz "starts_at", null: false
    t.integer "duration_seconds", null: false
    t.integer "repeat_mask", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "retired_at"
    t.index ["kaffeine_key"], name: "index_unique_active_kaffeine_schedule_key", unique: true, where: "(retired_at IS NULL)"
    t.index ["recording_intent_id"], name: "index_tv_kaffeine_schedule_links_on_recording_intent_id", unique: true
    t.check_constraint "duration_seconds >= 1 AND duration_seconds <= 86399", name: "tv_kaffeine_schedule_links_duration_check"
    t.check_constraint "kaffeine_key >= 1 AND kaffeine_key <= '4294967295'::bigint", name: "tv_kaffeine_schedule_links_key_check"
    t.check_constraint "origin::text = ANY (ARRAY['created_by_vidb'::character varying::text, 'preexisting'::character varying::text])", name: "tv_kaffeine_schedule_links_origin_check"
    t.check_constraint "repeat_mask >= 0 AND repeat_mask <= 127", name: "tv_kaffeine_schedule_links_repeat_check"
  end

  create_table "tv_recording_intents", force: :cascade do |t|
    t.bigint "broadcast_observation_id", null: false
    t.timestamptz "programme_starts_at", null: false
    t.timestamptz "programme_ends_at", null: false
    t.integer "requested_padding_before_seconds", default: 900, null: false
    t.integer "requested_padding_after_seconds", default: 900, null: false
    t.integer "effective_padding_before_seconds", default: 900, null: false
    t.integer "effective_padding_after_seconds", default: 900, null: false
    t.string "status", default: "selected", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "recording_verified_at"
    t.jsonb "capture_override", default: {}, null: false
    t.index ["broadcast_observation_id"], name: "index_tv_recording_intents_on_broadcast_observation_id", unique: true
    t.check_constraint "effective_padding_after_seconds >= 0", name: "tv_recording_intents_effective_padding_after_seconds_check"
    t.check_constraint "effective_padding_before_seconds >= 0", name: "tv_recording_intents_effective_padding_before_seconds_check"
    t.check_constraint "programme_ends_at > programme_starts_at", name: "tv_recording_intents_programme_interval_check"
    t.check_constraint "requested_padding_after_seconds >= 0", name: "tv_recording_intents_requested_padding_after_seconds_check"
    t.check_constraint "requested_padding_before_seconds >= 0", name: "tv_recording_intents_requested_padding_before_seconds_check"
    t.check_constraint "status::text = ANY (ARRAY['selected'::character varying::text, 'cancelled'::character varying::text])", name: "tv_recording_intents_status_check"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  create_table "video_assets", force: :cascade do |t|
    t.bigint "record_id", null: false
    t.string "status", default: "present", null: false
    t.text "last_known_path"
    t.integer "duration_minutes"
    t.bigint "byte_size"
    t.string "container"
    t.datetime "observed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "medium_id"
    t.bigint "language_version_id"
    t.jsonb "technical_details", default: {}, null: false
    t.integer "broadcast_part_number"
    t.jsonb "condition_details", default: {}, null: false
    t.index ["language_version_id"], name: "index_video_assets_on_language_version_id"
    t.index ["last_known_path"], name: "index_unique_present_video_asset_path", unique: true, where: "(((status)::text = 'present'::text) AND (last_known_path IS NOT NULL))"
    t.index ["medium_id"], name: "index_video_assets_on_medium_id"
    t.index ["record_id"], name: "index_video_assets_on_record_id"
    t.check_constraint "broadcast_part_number IS NULL OR broadcast_part_number > 0", name: "video_assets_broadcast_part_number_check"
    t.check_constraint "byte_size IS NULL OR byte_size >= 0", name: "video_assets_byte_size_check"
    t.check_constraint "duration_minutes IS NULL OR duration_minutes > 0", name: "video_assets_duration_check"
    t.check_constraint "jsonb_typeof(condition_details) = 'object'::text", name: "video_assets_condition_object"
    t.check_constraint "status::text <> 'present'::text OR NULLIF(btrim(last_known_path), ''::text) IS NOT NULL", name: "video_assets_present_path_check"
    t.check_constraint "status::text = ANY (ARRAY['present'::character varying::text, 'missing'::character varying::text, 'deleted'::character varying::text])", name: "video_assets_status_check"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "catalogue_episode_links", "records", on_delete: :cascade
  add_foreign_key "catalogue_episode_partitions", "records", on_delete: :cascade
  add_foreign_key "dvd_contents", "dvd_editions", on_delete: :cascade
  add_foreign_key "dvd_contents", "language_versions"
  add_foreign_key "dvd_contents", "records", on_delete: :cascade
  add_foreign_key "dvd_editions", "records", on_delete: :cascade
  add_foreign_key "reconciliation_case_reviews", "reconciliation_cases"
  add_foreign_key "reconciliation_case_reviews", "users"
  add_foreign_key "reconciliation_record_changes", "reconciliation_cases"
  add_foreign_key "reconciliation_rule_decisions", "users"
  add_foreign_key "reconciliation_runs", "users"
  add_foreign_key "record_posters", "records"
  add_foreign_key "record_ratings", "records"
  add_foreign_key "record_ratings", "users"
  add_foreign_key "records", "countries"
  add_foreign_key "records", "language_versions"
  add_foreign_key "tv_broadcast_observations", "tv_guide_channels", column: "guide_channel_id"
  add_foreign_key "tv_guide_channels", "tv_channels", column: "channel_id"
  add_foreign_key "tv_guide_channels", "tv_guide_sources", column: "guide_source_id"
  add_foreign_key "tv_guide_import_channels", "tv_guide_channels", column: "guide_channel_id"
  add_foreign_key "tv_guide_import_channels", "tv_guide_imports", column: "guide_import_id"
  add_foreign_key "tv_guide_import_observations", "tv_broadcast_observations", column: "broadcast_observation_id"
  add_foreign_key "tv_guide_import_observations", "tv_guide_imports", column: "guide_import_id"
  add_foreign_key "tv_guide_imports", "tv_guide_sources", column: "guide_source_id"
  add_foreign_key "tv_kaffeine_schedule_links", "tv_recording_intents", column: "recording_intent_id"
  add_foreign_key "tv_recording_intents", "tv_broadcast_observations", column: "broadcast_observation_id"
  add_foreign_key "video_assets", "language_versions"
  add_foreign_key "video_assets", "media"
  add_foreign_key "video_assets", "records"
end
