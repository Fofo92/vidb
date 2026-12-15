module Tv
  # Called under the Kaffeine lock. Track each external write for compensation.
  class RecordingPaddingAdjustment
    def initialize(intent:, client:, manager:, attributes:)
      @intent = intent
      @client = client
      @manager = manager
      @attributes = attributes
    end

    def call(change, schedules)
      @existing = RecordingIntent.find(change.fetch("intent_id"))
      @link = @existing.kaffeine_schedule_link
      @original = schedules.find { |schedule| schedule.key == change.fetch("key") }
      RecordingIntent.transaction { persist(change) }
      @incoming
    rescue StandardError
      compensate if @replacement
      raise
    end

    private

    def persist(change)
      @existing.lock!
      @intent.lock!
      @link.reload
      verify_existing!
      @replacement = @manager.create(**replacement_attributes(change))
      @manager.remove(@original)
      @incoming = @manager.create(**@attributes)
      persist_existing_padding(change)
      KaffeineScheduleLink.attach!(recording_intent: @intent, schedule: @incoming, origin: :created_by_vidb)
    end

    def persist_existing_padding(change)
      @existing.update!(effective_padding_before_seconds: change.fetch("before"),
                        effective_padding_after_seconds: change.fetch("after"))
      attach_existing(@replacement, :created_by_vidb)
    end

    def verify_existing!
      unless @link.matches?(@original) && @existing.status_selected? && @intent.status_selected? &&
             @original.starts_at > Time.current + KaffeineScheduleManager::REPLACEMENT_GUARD_SECONDS
        raise MultiplexCapacityGuard::Warning, "La programmation à ajuster a changé. Relance la programmation."
      end
    end

    def replacement_attributes(change)
      starts_at = Time.iso8601(change.fetch("starts_at"))
      ends_at = Time.iso8601(change.fetch("ends_at"))
      original_attributes.merge(starts_at:, duration_seconds: (ends_at - starts_at).to_i)
    end

    def original_attributes
      @original.to_h.slice(*KaffeineScheduleManager::VERIFIED_ATTRIBUTES)
    end

    def compensate
      @manager.remove(@incoming) if @incoming
      restored = @client.schedules.find { |schedule| schedule == @original }
      restored ||= @manager.create(**original_attributes)
      @manager.remove(@replacement)
      attach_existing(restored, :created_by_vidb) if restored.key != @original.key
    rescue StandardError => e
      Rails.logger.error("Kaffeine padding compensation failed: #{e.class}: #{e.message}")
      raise MultiplexCapacityGuard::Warning, "Rétablissement non confirmé. Vérifie les deux captures dans Kaffeine."
    end

    def attach_existing(schedule, origin)
      KaffeineScheduleLinkAttachment.new(recording_intent: @existing, schedule:, origin:, link: @link.reload).call
    end
  end
end
