# frozen_string_literal: true

module VideoAssets
  # The receipt is kept on the copy, even when the montage is no longer available.
  module ExportDisplay
    module_function

    def label(asset)
      receipt = asset.technical_details['video_encoder_export']
      return unless receipt.is_a?(Hash) && receipt['format'] == 'video_encoder.completed_export'

      day = export_day(receipt['completed_at'])
      day ? "Encodé avec video_encoder le #{day}" : 'Encodé avec video_encoder'
    end

    def badges(assets, works)
      groups = assets.group_by { |asset| origin(asset) }
      %w[blue orange].filter_map do |tone|
        group = groups[tone]
        next unless group

        ratio = badge_ratio(group, works, assets.size)
        [tone, ratio, description(group, tone, ratio, works)]
      end
    end

    def badge_ratio(group, works, total)
      return unless works || total > 1

      count = works ? group.map(&:record_id).uniq.size : group.size
      "#{count}/#{works || total}"
    end

    def origin(asset)
      receipt = asset.technical_details['video_encoder_export']
      return 'blue' if receipt.is_a?(Hash) && receipt['format'] == 'video_encoder.completed_export'

      'orange'
    end

    def description(group, tone, ratio, works)
      return label(group.first) if ratio.nil? && tone == 'blue'

      kind = tone == 'blue' ? 'avec reçu video_encoder' : 'sans reçu video_encoder'
      unit = works ? 'Œuvres avec une copie' : 'Copies'
      [unit, kind, ratio].compact.join(' ')
    end

    def export_day(value)
      Time.iso8601(value.to_s).in_time_zone('Europe/Paris').strftime('%d/%m/%Y')
    rescue ArgumentError, RangeError
      nil
    end

    def source_day(value)
      Date.iso8601(value.to_s).strftime('%d/%m/%Y')
    rescue ArgumentError
      value
    end
  end
end
