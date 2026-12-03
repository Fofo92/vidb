# frozen_string_literal: true

module VideoAssets
  class UnreferencedDuplicateReview
    EXTENSIONS = %w[.mkv .m4v .mp4 .avi].freeze
    VERSION_SUFFIX = /_(?:vf|vm|vmst|vost|vo|incomplet)\z/i

    def initialize(snapshot:, assets:)
      @entries = snapshot&.fetch(:entries, []) || []
      @known = assets.to_set(&:last_known_path)
      @present = assets.select(&:status_present?).group_by { |asset| identity(asset.last_known_path) }
    end

    def call
      candidates = @entries.uniq { |entry| entry[:path] }.filter_map { |entry| candidate(entry) }
      candidates.group_by(&:first).map do |copies, matches|
        record = copies.first.record
        { records: [record], years: { record.id => record.year }, copies: { record.id => copies },
          disk: true, unreferenced: matches.map(&:last) }
      end
    end

    private

    def candidate(entry)
      path = entry.fetch(:path)
      return if @known.include?(path)

      key = identity(path)
      copies = @present[key] if key
      return if copies.blank? || copies.map { |asset| [asset.record_id, asset.broadcast_part_number] }.uniq.many?

      [copies, entry]
    end

    def identity(path)
      return unless path.to_s.start_with?('/videos/') && Pathname.new(path).cleanpath.to_s == path

      extension = File.extname(path)
      return unless EXTENSIONS.include?(extension.downcase)

      name = File.basename(path, extension)
      name = name.sub(VERSION_SUFFIX, '') while name.match?(VERSION_SUFFIX)
      [File.dirname(path), name.unicode_normalize(:nfc).downcase] if name.present?
    end
  end
end
