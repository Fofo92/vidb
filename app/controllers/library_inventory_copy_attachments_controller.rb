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

  def preview
    @errors = []
    @rows = params.permit(paths: []).fetch(:paths, []).uniq.filter_map { |path| preview_row(path) }
    @versions = LanguageVersion.order(:short_name)
  end

  def create_batch
    @errors = []
    rows = params.permit(attachments: %i[confirmation language_version_id]).fetch(:attachments, [])
    @attached_count = rows.count { |row| attach_row(row) }
    @rows = []
    render :preview, status: (@errors.empty? ? :ok : :unprocessable_content)
  end

  private

  def preview_row(path)
    group = attachment_groups.find { |item| item[:unreferenced].any? { |entry| entry[:path] == path } }
    raise InvalidCandidate, 'Proposition introuvable. Actualise l’inventaire.' unless group

    record = group[:records].first
    _, entry = candidate(record, path)
    identity = VideoAssets::RelocationFileIdentity.call(verified_stat(path, entry))
    token = verifier.generate([current_user.id, record.id, path, identity], expires_in: 30.minutes)
    { record: record, path: path, size: entry.fetch(:size), confirmation: token }
  rescue InvalidCandidate, SystemCallError => e
    @errors << [path, e.message]
    nil
  end

  def attach_row(row)
    user_id, record_id, path, identity = verifier.verified(row.fetch(:confirmation))
    raise InvalidCandidate, 'Confirmation expirée ou invalide.' unless user_id == current_user.id

    record = Record.find(record_id)
    language = LanguageVersion.find(row.fetch(:language_version_id))
    record.with_lock { attach(record, language, path, identity: identity) }
    true
  rescue InvalidCandidate, SystemCallError, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique,
         ActiveRecord::RecordNotFound, KeyError => e
    @errors << [path, e.message]
    false
  end

  def verifier
    Rails.application.message_verifier('inventory-copy-attachment')
  end

  def attachment_groups
    @attachment_groups ||= VideoAssets::UnreferencedDuplicateReview.new(
      snapshot: VideoAssets::InventorySnapshot.new.call, assets: VideoAsset.includes(:record).to_a
    ).call
  end


  def attach(record, language, path, identity: nil)
    copy, entry = candidate(record, path)
    stat = verified_stat(path, entry)
    if identity && identity.stringify_keys != VideoAssets::RelocationFileIdentity.call(stat).stringify_keys
      raise InvalidCandidate, 'Le fichier a changé depuis la confirmation.'
    end

    record.video_assets.create!(last_known_path: path, status: 'present', language_version: language,
                                broadcast_part_number: copy.broadcast_part_number, byte_size: stat.size,
                                observed_at: Time.current, container: File.extname(path).delete_prefix('.').downcase)
  end

  def candidate(record, path)
    group = attachment_groups.find do |item|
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
