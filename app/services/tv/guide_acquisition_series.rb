module Tv
  class GuideAcquisitionSeries
    def call(acquisitions)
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
