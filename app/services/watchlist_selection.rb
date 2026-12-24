# frozen_string_literal: true

# Read-only selection based on the catalogue and its indexed disk copies.
class WatchlistSelection
  Work = Data.define(:record, :genders, :episodes, :copies, :next_episode, :seen_count, :complete)

  def initialize(filters)
    @filters = filters
  end

  def call
    records = Record.includes(:genders).to_a
    by_id = records.index_by(&:id)
    episodes = records.select(&:record_kind_episode?).group_by { |episode| episode.ancestor_ids.first }
    assets = VideoAsset.status_present.includes(:language_version).group_by(&:record_id)
    metadata = RecordMetadataValues.new(records: records)
    records.filter_map { |record| work(record, episodes, assets, by_id, metadata) }
           .sort_by { |item| [title(item.record).downcase, item.record.id] }
  end

  private

  def title(record)
    record.french_title.presence || record.original_title.to_s
  end

  def work(record, episodes, assets, by_id, metadata)
    return unless selected_kind?(record)

    genders = metadata.genders(record)
    return unless @filters[:gender_id].blank? || genders.any? { |genre| genre.id.to_s == @filters[:gender_id] }

    if record.record_kind_series?
      series_work(record, genders, episodes.fetch(record.id, []), assets, by_id)
    else
      film_work(record, genders, assets.fetch(record.id, []))
    end
  end

  def selected_kind?(record)
    return @filters[:kind] != 'film' if record.record_kind_series?

    record.record_kind_standalone_video? && @filters[:kind] != 'series'
  end

  def film_work(record, genders, assets)
    return if record.is_seen? || assets.empty?

    copies = viewing_copies(assets)
    complete = complete_copies?(copies, record)
    return if !complete && !expanded?
    return if copies.empty?

    Work.new(record:, genders:, episodes: [], copies:, next_episode: nil, seen_count: 0, complete:)
  end

  def series_work(record, genders, episodes, assets, by_id)
    episodes = episodes.sort_by { |episode| episode_order(episode, by_id) }
    return if @filters[:viewing] == 'new' && episodes.any?(&:is_seen?)

    copies = episodes.to_h { |episode| [episode.id, viewing_copies(assets.fetch(episode.id, []))] }
    next_episode = next_unseen_episode(episodes, copies)
    return unless next_episode

    build_series(record:, genders:, episodes:, copies:, next_episode:)
  end

  def next_unseen_episode(episodes, copies)
    episodes.find { |episode| !episode.is_seen? && copies.fetch(episode.id).any? }
  end

  def build_series(record:, genders:, episodes:, copies:, next_episode:)
    complete = episodes.all? { |episode| complete_copies?(copies.fetch(episode.id), episode) }
    return if !complete && !expanded?

    Work.new(record:, genders:, episodes:, copies:, next_episode:, seen_count: episodes.count(&:is_seen?), complete:)
  end

  def episode_order(episode, by_id)
    parent = by_id[episode.parent_id]
    season_rank = parent.rank if parent&.record_kind_season?
    [season_rank || 0, episode.rank || Float::INFINITY, episode.id]
  end

  def viewing_copies(assets)
    usable = assets.select { |asset| usable_copy?(asset) }
    (expanded? ? assets : usable).sort_by do |asset|
      [usable.include?(asset) ? 0 : 1, asset.broadcast_part_number || 0,
       asset.technical_details.dig('copy_preference', 'preferred') == true ? 0 : 1, asset.id]
    end
  end

  def complete_copies?(copies, record)
    VideoAssets::PartCoverage.available?(copies.select { |asset| usable_copy?(asset) },
                                         expected_parts: record.broadcast_part_count)
  end

  def usable_copy?(asset)
    condition = asset.effective_condition
    condition['integrality'] != 'incomplete' && !%w[light severe].include?(condition['damage'])
  end

  def expanded?
    @filters[:availability] == 'all'
  end
end
