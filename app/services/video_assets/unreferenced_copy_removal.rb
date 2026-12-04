# frozen_string_literal: true

module VideoAssets
  class UnreferencedCopyRemoval
    class Error < StandardError; end

    def initialize(user:, bridge: CopyRemovalBridge.new)
      @user = user
      @bridge = bridge
    end

    def confirmation(entry)
      path = entry.fetch(:path)
      ensure_unreferenced!(path)
      verify_snapshot!(path, entry)
      request = @bridge.call('operation' => 'preview', 'path' => path)
      verify_snapshot!(path, entry)
      plan = { 'user_id' => @user.id, 'path' => path, 'request' => request.merge('id' => SecureRandom.uuid) }
      verifier.generate(plan, expires_in: 30.minutes)
    end

    def call(token)
      plan = verifier.verified(token)
      raise Error, 'Confirmation expirée ou invalide.' unless plan.is_a?(Hash) && plan['user_id'] == @user.id

      ensure_unreferenced!(plan.fetch('path'))
      request = plan.fetch('request')
      receipt = @bridge.call(request.merge('operation' => 'remove'))
      return receipt if receipt['path'] == plan['path'] && receipt['id'] == request['id'] &&
                        receipt['directory'].is_a?(String)

      raise Error, 'Réponse de corbeille incohérente : vérification nécessaire.'
    end

    private

    def verifier
      Rails.application.message_verifier('unreferenced-copy-removal')
    end

    def ensure_unreferenced!(path)
      return unless VideoAsset.exists?(last_known_path: path)

      raise Error, 'Ce fichier est désormais référencé. Renouvelle la sélection.'
    end

    def verify_snapshot!(path, entry)
      stat = File.lstat(path)
      return if stat.file? && stat.size == entry.fetch(:size) &&
                stat.mtime.to_i == Time.iso8601(entry.fetch(:modified_at)).to_i

      raise Error, 'Le fichier a changé depuis le scan. Actualise l’inventaire.'
    end
  end
end
