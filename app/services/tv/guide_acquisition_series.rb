module Tv
  class GuideAcquisitionSeries
    def call(acquisitions, programmes: [])
      matched = series_from_records(acquisitions)
      candidates = programmes.select do |programme|
        acquired = acquisitions[programme.id]
        acquired && acquired.record_id.nil? && %w[capture quarantine].include?(acquired.kind)
      end

      series_from_guide(candidates).merge(matched)
    end

    private

    def series_from_guide(programmes)
      return {} if programmes.empty?

      roots = Record.where(record_kind: 'series').each_with_object({}) do |record, index|
        AcquiredEpisodeIdentity.titles(record).each { |name| (index[name] ||= []) << record }
      end

      programmes.filter_map do |programme|
        key = AcquiredEpisodeIdentity.key(programme)
        matches = roots.fetch(key&.first, [])
        [programme.id, matches.first] if matches.one?
      end.to_h
    end

    def series_from_records(acquisitions)
      paths = Record.where(id: acquisitions.values.filter_map(&:record_id), record_kind: 'episode')
                    .pluck(:id, :ancestry).to_h
      ancestor_ids = paths.transform_values { |path| path.to_s.split('/').map(&:to_i).reverse }
      series = Record.where(id: ancestor_ids.values.flatten.uniq, record_kind: 'series').index_by(&:id)

      acquisitions.transform_values do |acquisition|
        ancestor_ids.fetch(acquisition.record_id, []).filter_map { |id| series[id] }.first
      end.compact
    end
  end
end
