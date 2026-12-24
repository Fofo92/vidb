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

    def badge(assets)
      return if assets.empty?

      encoded = assets.count do |asset|
        receipt = asset.technical_details['video_encoder_export']
        receipt.is_a?(Hash) && receipt['format'] == 'video_encoder.completed_export'
      end
      ratio = "#{encoded}/#{assets.size}"
      title = label(assets.first) if assets.one?
      [ratio, title || "Copies présentes avec reçu video_encoder : #{ratio}"]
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
