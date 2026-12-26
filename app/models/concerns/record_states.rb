# frozen_string_literal: true

module RecordStates
  extend ActiveSupport::Concern

  FIELDS = %i[is_recorded is_available is_seen is_checked].freeze

  included do
    before_validation :preserve_recording_history
    before_create :confirm_initial_unseen_state
  end

  class_methods do
    # SQL equivalent of PartCoverage.available? for aggregate statistics.
    def available_record_ids
      VideoAsset.joins(:record).where(status: 'present').select(:record_id)
                .group(:record_id, 'records.broadcast_part_count').having(<<~SQL)
                  BOOL_OR(video_assets.broadcast_part_number IS NULL)
                  OR (records.broadcast_part_count > 1
                      AND MIN(video_assets.broadcast_part_number) = 1
                      AND MAX(video_assets.broadcast_part_number) = records.broadcast_part_count
                      AND COUNT(DISTINCT video_assets.broadcast_part_number) = records.broadcast_part_count)
                SQL
    end

    def number_of_seen_and_removed_records
      where(is_seen: true).where.not(id: available_record_ids).count
    end

    def number_of_seen_and_available_records
      where(is_seen: true, id: available_record_ids).count
    end

    def number_of_unseen_and_available_records
      where(is_seen: [false, nil], id: available_record_ids).count
    end

    def number_of_unseen_and_removed_records
      where(is_seen: [false, nil]).where.not(id: available_record_ids).count
    end
  end

  def state_container?
    %w[collection series season].include?(record_kind) || (persisted? && has_children?)
  end

  def state_leaves
    return state_container? ? [] : [self] unless persisted? && has_children?

    records = descendants.includes(:video_assets).to_a
    parent_ids = records.filter_map { |item| item.ancestry.to_s.split('/').last&.to_i }
    records.reject { |item| parent_ids.include?(item.id) || %w[collection series season].include?(item.record_kind) }
  end

  def state_counts
    leaves = state_leaves
    FIELDS.to_h do |field|
      values = leaves.map { |leaf| leaf.effective_state(field) }
      [field, { yes: values.count(true), no: values.count(false), unknown: values.count(nil), total: leaves.length }]
    end
  end

  def effective_state(field)
    raise ArgumentError, 'Unsupported state' unless FIELDS.include?(field)
    return is_seen == true if field == :is_seen

    return is_checked if field == :is_checked
    return complete_video_asset_coverage?(video_assets.to_a) if field == :is_available

    ever_acquired
  end

  def refresh_video_asset_states!
    return if state_container?

    with_lock do
      assets = video_assets.reload.to_a
      covered = VideoAssets::PartCoverage.recorded?(assets, expected_parts: broadcast_part_count)
      recorded = is_recorded == true || is_available == true || covered
      states = { is_recorded: recorded, is_available: complete_video_asset_coverage?(assets) }
      states[:ever_acquired] = true if covered
      # These derived flags must not revalidate unrelated legacy catalogue metadata.
      changed = states.any? { |key, value| public_send(key) != value }
      update_columns(states.merge(updated_at: Time.current)) if changed
    end
  end

  private

  def confirm_initial_unseen_state
    return if state_container? || is_seen != false

    self.seen_state_confirmed_at ||= Time.current
  end

  def preserve_recording_history
    return if state_container?

    self.is_recorded = true if is_recorded_in_database == true || is_available == true
    return unless persisted? && video_assets.exists?

    assets = video_assets.reload.to_a
    self.ever_acquired = true if VideoAssets::PartCoverage.recorded?(assets, expected_parts: broadcast_part_count)
    self.is_recorded = true if ever_acquired
    self.is_available = complete_video_asset_coverage?(assets)
  end

  def complete_video_asset_coverage?(assets)
    VideoAssets::PartCoverage.available?(assets, expected_parts: broadcast_part_count)
  end
end
