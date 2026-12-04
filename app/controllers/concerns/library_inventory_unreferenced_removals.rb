# frozen_string_literal: true

module LibraryInventoryUnreferencedRemovals
  private

  def preview_unreferenced_removals
    paths = params.permit(paths: []).fetch(:paths, []).uniq
    entries = @duplicates.flat_map { |group| group.fetch(:unreferenced, []) }.index_by { |entry| entry.fetch(:path) }
    paths.map do |path|
      entry = entries[path]
      next { path: path, error: 'Le fichier ne figure plus dans les doublons proposés.' } unless entry

      preview_unreferenced(entry)
    end
  end

  def preview_unreferenced(entry)
    path = entry.fetch(:path)
    token = unreferenced_removal.confirmation(entry)
    { path: path, size: entry[:size], confirmation: token }
  rescue VideoAssets::UnreferencedCopyRemoval::Error, VideoAssets::CopyRemovalBridge::Error, SystemCallError => e
    { path: path, error: e.message }
  end

  def remove_unreferenced(token)
    unreferenced_removal.call(token)
    { error: nil }
  rescue VideoAssets::UnreferencedCopyRemoval::Error, VideoAssets::CopyRemovalBridge::Error, SystemCallError => e
    { error: e.message }
  end

  def unreferenced_removal
    @unreferenced_removal ||= VideoAssets::UnreferencedCopyRemoval.new(user: current_user)
  end
end
