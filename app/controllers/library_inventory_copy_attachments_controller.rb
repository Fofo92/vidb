# frozen_string_literal: true

class LibraryInventoryCopyAttachmentsController < ApplicationController
  class InvalidCandidate < StandardError; end

  def create
    record = Record.find(params.require(:record_id))
    language = LanguageVersion.find(params.require(:language_version_id))
    record.with_lock { attach(record, language, params.require(:path)) }
    redirect_to library_inventory_path(q: record.id), notice: 'Copie rattachée à la fiche.', status: :see_other
  rescue InvalidCandidate, SystemCallError, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique => e
    redirect_to library_inventory_path(q: params[:record_id]), alert: e.message, status: :see_other
  end

  private

  def attach(record, language, path)
    copy, entry = candidate(record, path)
    stat = verified_stat(path, entry)
    record.video_assets.create!(last_known_path: path, status: 'present', language_version: language,
                                broadcast_part_number: copy.broadcast_part_number, byte_size: stat.size,
                                observed_at: Time.current, container: File.extname(path).delete_prefix('.').downcase)
  end

  def candidate(record, path)
    snapshot = VideoAssets::InventorySnapshot.new.call
    assets = VideoAsset.includes(:record).to_a
    groups = VideoAssets::UnreferencedDuplicateReview.new(snapshot: snapshot, assets: assets).call
    group = groups.find do |item|
      item[:copies].key?(record.id) && item[:unreferenced].any? { |entry| entry[:path] == path }
    end
    raise InvalidCandidate, 'Ce fichier ne correspond plus à une proposition de cette fiche.' unless group

    [group[:copies].fetch(record.id).first, group[:unreferenced].find { |entry| entry[:path] == path }]
  end

  def verified_stat(path, entry)
    stat = File.lstat(path)
    unless stat.file? && File.realpath(path) == path && stat.size == entry.fetch(:size) &&
           stat.mtime.to_i == Time.iso8601(entry.fetch(:modified_at)).to_i
      raise InvalidCandidate, 'Le fichier a changé depuis le scan. Actualise l’inventaire.'
    end

    stat
  end
end
