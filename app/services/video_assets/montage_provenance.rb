# frozen_string_literal: true

module VideoAssets
  # Resolve the source while Kaffeine schedule history is available.
  module MontageProvenance
    module_function

    def call(receipt)
      entries = receipt['montage_sources']
      return {} unless entries.is_a?(Array)

      sources = entries.grep(Hash).filter_map { |entry| describe(entry) }
      return {} if sources.empty?

      { 'video_encoder_provenance' => { 'version' => 2, 'sources' => sources } }
    end

    def describe(entry)
      name = entry['name']
      return unless name.is_a?(String) && name.present? && !name.include?("\0")

      source = { 'name' => File.basename(name) }
      return source unless name.match?(/\.m2t\z/i) && entry['modified_at'].is_a?(String)

      source.merge(schedule(name, entry['modified_at']))
    end

    def schedule(name, timestamp)
      modified = Time.iso8601(timestamp)
      matches = matching_schedules(name, modified)
      return {} unless matches.one?

      channel, start = matches.first
      { 'channel' => channel, 'capture_date' => start.in_time_zone('Europe/Paris').to_date.iso8601 }
    rescue ArgumentError, RangeError
      {}
    end

    def matching_schedules(name, modified)
      title = name.delete_suffix(File.extname(name))
      Tv::KaffeineScheduleLink.where('LOWER(name) = LOWER(?)', title)
                              .where("starts_at + duration_seconds * INTERVAL '1 second' BETWEEN ? AND ?",
                                     modified - 60, modified + 60)
                              .distinct.limit(2).pluck(:channel, :starts_at, :duration_seconds)
    end
  end
end
